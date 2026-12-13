#target wasm binary
#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload KV = "wasm.bats-packages.dev/bridge/src/kv.bats"
staload IDB = "wasm.bats-packages.dev/bridge/src/idb.bats"
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"
staload WI = "wasm.bats-packages.dev/bridge/src/window.bats"

(* kv_write_all (bridge#332): the store's entries and a get of one key, then a
   batch of four operations (three puts and a delete), then the same reads, then
   a batch that is no batch and a batch with a put of no bytes; each answer is
   logged as its constructor. check.mjs plays it in the app (a stand-in
   Filesystem that stops after its n-th call, for each n) and in a browser
   (fake-indexeddb) *)

fn exact {n:pos | n < 256} (s: string n): [l:agz] $A.arr(byte, l, n) = let
  val n = g1u2i(string1_length(s))
  val a = $A.alloc<byte>(n)
  val () = $A.write_text(a, 0, $A.text_lit(s), n)
in a end

fn lit {n:pos | n < 256} (s: string n): [l:agz] @($A.frozen(byte, l, n, 1), $A.borrow(byte, l, n)) =
  $A.freeze<byte>(exact(s))

fn rel {l:agz}{n:nat} (fz: $A.frozen(byte, l, n, 1), b: $A.borrow(byte, l, n)): void = let
  val () = $A.drop<byte>(fz, b)
in $A.free<byte>($A.thaw<byte>(fz)) end

fn say {n:pos | n < 256} (line: string n): void = let
  val @(fz, b) = lit(line)
  val () = $WI.log($WI.Info(), b, g1u2i(string1_length(line)))
in rel(fz, b) end

(* The bytes of a blob as the next log line, and freed *)
fn say_blob {k:nat} (blob: $DC.dblob(k)): void = let
  val k = $DC.blob_len(blob)
in
  if k > 0 then (if k <= 4096 then let
      val out = $A.alloc<byte>(k)
      val () = $DC.blob_read(blob, 0, out, k)
      val @(fz, b) = $A.freeze<byte>(out)
      val () = $WI.log($WI.Info(), b, k)
      val () = $A.drop<byte>(fz, b)
      val () = $A.free<byte>($A.thaw<byte>(fz))
    in $DC.blob_free(blob) end
    else let val () = say("text: long") in $DC.blob_free(blob) end)
  else let val () = say("text: empty") in $DC.blob_free(blob) end
end

fn say_text {n:pos | n < 256} (label: string n, text: $R.option([k:nat] $DC.dblob(k))): void = let
  val () = say(label)
in
  case+ text of
  | ~$R.none() => say("text: none")
  | ~$R.some(blob) => say_blob(blob)
end

fn taken_cause (c: $KV.kv_cause): void =
  case+ c of
  | ~$KV.ViaIdb(i) => let val () = say("unreadable: idb") in $IDB.unreadable_cause_free(i) end
  | ~$KV.FileNotHere() => say("unreadable: file not here")
  | ~$KV.FileEmpty() => say("unreadable: file empty")
  | ~$KV.FileRejected(t) => say_text("unreadable: file rejected", t)
  | ~$KV.FileThrown(t) => say_text("unreadable: file thrown", t)
  | ~$KV.FileUnexpected(code) =>
    (if code = 9 then say("unreadable: unexpected code 9") else say("unreadable: unexpected other code"))

fn taken_lookup {n:pos | n < 256} (label: string n, a: $KV.kv_lookup): void =
  case+ a of
  | ~$KV.KvFound(b) => let val () = say(label) val () = say("found") in say_blob(b) end
  | ~$KV.KvAbsent() => let val () = say(label) in say("absent") end
  | ~$KV.KvUnreadable(c) => let val () = say(label) in taken_cause(c) end

fn taken_stored {n:pos | n < 256} (label: string n, a: $KV.kv_stored): void =
  case+ a of
  | ~$KV.KvStored() => let val () = say(label) in say("stored") end
  | ~$KV.KvNotStoredIdb() => let val () = say(label) in say("not stored: idb") end
  | ~$KV.KvWriteNotHere() => let val () = say(label) in say("not stored: not here") end
  | ~$KV.KvWriteRejected(t) => let val () = say(label) in say_text("not stored: rejected", t) end
  | ~$KV.KvRenameRejected(t) => let val () = say(label) in say_text("not stored: rename rejected", t) end
  | ~$KV.KvWriteThrown(t) => let val () = say(label) in say_text("not stored: thrown", t) end
  | ~$KV.KvBatchMalformed() => let val () = say(label) in say("not stored: batch malformed") end
  | ~$KV.KvJournalMalformed() => let val () = say(label) in say("not stored: journal malformed") end
  | ~$KV.KvWriteUnexpected(code) => let val () = say(label) in
    (if code = 9 then say("not stored: unexpected code 9") else say("not stored: unexpected other code")) end


(* The batch's bytes: a u8 operation (1 put, 2 delete), a u16le key length, the
   key, and for a put a u32le value length and the value *)
stadef BATCH_SIZE = 43

fn put_text {l:agz}{offset,n:nat | offset + n <= BATCH_SIZE}
  (buffer: !$A.arr(byte, l, BATCH_SIZE), offset: int offset, s: string n): int(offset + n) = let
  val n = g1u2i(string1_length(s))
  val () = $A.write_text(buffer, offset, $A.text_lit(s), n)
in offset + n end

fn put_op {l:agz}{offset,nk,nv:nat | nk < 256; nv < 256; offset + 7 + nk + nv <= BATCH_SIZE}
  (buffer: !$A.arr(byte, l, BATCH_SIZE), offset: int offset, key: string nk, value: string nv)
  : int(offset + 7 + nk + nv) = let
  val () = $A.write_byte(buffer, offset, 1)
  val () = $A.write_u16le(buffer, offset + 1, g1u2i(string1_length(key)))
  val after_key = put_text(buffer, offset + 3, key)
  val () = $A.write_i32(buffer, after_key, g1u2i(string1_length(value)))
in put_text(buffer, after_key + 4, value) end

fn delete_op {l:agz}{offset,nk:nat | nk < 256; offset + 3 + nk <= BATCH_SIZE}
  (buffer: !$A.arr(byte, l, BATCH_SIZE), offset: int offset, key: string nk): int(offset + 3 + nk) = let
  val () = $A.write_byte(buffer, offset, 2)
  val () = $A.write_u16le(buffer, offset + 1, g1u2i(string1_length(key)))
in put_text(buffer, offset + 3, key) end

fn four_ops (): [l:agz] $A.arr(byte, l, BATCH_SIZE) = let
  val buffer = $A.alloc<byte>(BATCH_SIZE)
  val at = put_op(buffer, 0, "a", "new-a")
  val at = put_op(buffer, at, "b", "new-b")
  val at = delete_op(buffer, at, "c")
  val _ = put_op(buffer, at, "d", "new-d")
in buffer end

fn prefix_all (): $P.promise($KV.kv_lookup, $P.Chained) = let
  val @(kz, kb) = lit("x")
  val @(left, right) = $A.borrow_split<byte>(kz, kb, 0)
  val p = $KV.kv_get_prefix(left, 0)
  val () = $A.drop<byte>(kz, $A.borrow_join<byte>(kz, left, right))
  val () = $A.free<byte>($A.thaw<byte>(kz))
in p end

(* The reads that show the store: one key, then every entry *)
fn state {n:pos | n < 256} (label: string n, next: () -> void): void = let
  val () = say(label)
  val @(kz, kb) = lit("b")
  val p = $KV.kv_get(kb, 1)
  val () = rel(kz, kb)
in $P.finish<$KV.kv_lookup>(p, llam (a) => let
    val () = taken_lookup("get b", a)
  in $P.finish<$KV.kv_lookup>(prefix_all(), llam (a2) => let
      val () = taken_lookup("entries", a2)
    in next() end) end) end

fn s6 (): void = say("done")

(* a put of no bytes: the app does not keep what it cannot read back *)
fn s5 (): void = let
  val buffer = $A.alloc<byte>(BATCH_SIZE)
  val _ = put_op(buffer, 0, "e", "")
  val @(fz, b) = $A.freeze<byte>(buffer)
  val @(left, right) = $A.borrow_split<byte>(fz, b, 8)
  val p = $KV.kv_write_all(left, 8)
  val () = $A.drop<byte>(fz, $A.borrow_join<byte>(fz, left, right))
  val () = $A.free<byte>($A.thaw<byte>(fz))
in $P.finish<$KV.kv_stored>(p, llam (a) => let
    val () = taken_stored("empty put", a)
  in s6() end) end

(* bytes that are no batch: an operation 9 *)
fn s4 (): void = let
  val buffer = $A.alloc<byte>(BATCH_SIZE)
  val () = $A.write_byte(buffer, 0, 9)
  val () = $A.write_u16le(buffer, 1, 1)
  val _ = put_text(buffer, 3, "z")
  val @(fz, b) = $A.freeze<byte>(buffer)
  val @(left, right) = $A.borrow_split<byte>(fz, b, 4)
  val p = $KV.kv_write_all(left, 4)
  val () = $A.drop<byte>(fz, $A.borrow_join<byte>(fz, left, right))
  val () = $A.free<byte>($A.thaw<byte>(fz))
in $P.finish<$KV.kv_stored>(p, llam (a) => let
    val () = taken_stored("not a batch", a)
  in s5() end) end

fn s3 (): void = state("state after", s4)

fn s2 (): void = let
  val @(fz, b) = $A.freeze<byte>(four_ops())
  val p = $KV.kv_write_all(b, BATCH_SIZE)
  val () = $A.drop<byte>(fz, b)
  val () = $A.free<byte>($A.thaw<byte>(fz))
in $P.finish<$KV.kv_stored>(p, llam (a) => let
    val () = taken_stored("write all", a)
  in s3() end) end

implement main0 () = state("state before", s2)
