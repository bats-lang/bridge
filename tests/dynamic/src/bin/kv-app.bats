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

(* kv (bridge#330): a fixed sequence of calls, each answer logged as its
   constructor with the text or the bytes it holds. check.mjs plays it in the
   app (a stand-in Filesystem) and in a browser (fake-indexeddb) *)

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

fn t2 (): void = let
  val @(kz, kb) = lit("k")
  val @(vz, vb) = lit("three")
  val p1 = $KV.kv_put(kb, 1, vb, 5)
  val p2 = $KV.kv_get_prefix(kb, 1)
  val () = rel(vz, vb)
  val () = rel(kz, kb)
  val () = $P.finish<$KV.kv_stored>(p1, llam (a) => taken_stored("put at once", a))
in $P.finish<$KV.kv_lookup>(p2, llam (a) => taken_lookup("prefix at once", a)) end

fn t1 (): void = let
  val @(kz, kb) = lit("x")
  val @(left, right) = $A.borrow_split<byte>(kz, kb, 0)
  val p = $KV.kv_get_prefix(left, 0)
  val () = $A.drop<byte>(kz, $A.borrow_join<byte>(kz, left, right))
  val () = $A.free<byte>($A.thaw<byte>(kz))
in $P.finish<$KV.kv_lookup>(p, llam (a) => let
    val () = taken_lookup("prefix all", a)
  in t2() end) end

fn t0 (): void = let
  val @(kz, kb) = lit("k")
  val p = $KV.kv_get_prefix(kb, 1)
  val () = rel(kz, kb)
in $P.finish<$KV.kv_lookup>(p, llam (a) => let
    val () = taken_lookup("prefix k", a)
  in t1() end) end

fn s12 (): void = let
  val @(kz, kb) = lit("x")
  val @(left, right) = $A.borrow_split<byte>(kz, kb, 0)
  val p = $KV.kv_list_keys(left, 0)
  val () = $A.drop<byte>(kz, $A.borrow_join<byte>(kz, left, right))
  val () = $A.free<byte>($A.thaw<byte>(kz))
in $P.finish<$KV.kv_lookup>(p, llam (a) => let
    val () = taken_lookup("keys all", a)
  in t0() end) end

fn s11 (): void = let
  val @(kz, kb) = lit("a b")
  val p = $KV.kv_get(kb, 3)
  val () = rel(kz, kb)
in $P.finish<$KV.kv_lookup>(p, llam (a) => let
    val () = taken_lookup("get", a)
  in s12() end) end

fn s10 (): void = let
  val @(kz, kb) = lit("a b")
  val p = $KV.kv_delete(kb, 3)
  val () = rel(kz, kb)
in $P.finish<$KV.kv_stored>(p, llam (a) => let
    val () = taken_stored("delete", a)
  in s11() end) end

fn s9 (): void = let
  val @(kz, kb) = lit("a b")
  val p = $KV.kv_delete(kb, 3)
  val () = rel(kz, kb)
in $P.finish<$KV.kv_stored>(p, llam (a) => let
    val () = taken_stored("delete", a)
  in s10() end) end

fn s8 (): void = let
  val @(kz, kb) = lit("k")
  val p = $KV.kv_list_keys(kb, 1)
  val () = rel(kz, kb)
in $P.finish<$KV.kv_lookup>(p, llam (a) => let
    val () = taken_lookup("keys with prefix", a)
  in s9() end) end

fn s7 (): void = let
  val @(kz, kb) = lit("x")
  val @(left, right) = $A.borrow_split<byte>(kz, kb, 0)
  val p = $KV.kv_list_keys(left, 0)
  val () = $A.drop<byte>(kz, $A.borrow_join<byte>(kz, left, right))
  val () = $A.free<byte>($A.thaw<byte>(kz))
in $P.finish<$KV.kv_lookup>(p, llam (a) => let
    val () = taken_lookup("keys all", a)
  in s8() end) end

fn s6 (): void = let
  val @(kz, kb) = lit("a b")
  val p = $KV.kv_get(kb, 3)
  val () = rel(kz, kb)
in $P.finish<$KV.kv_lookup>(p, llam (a) => let
    val () = taken_lookup("get", a)
  in s7() end) end

fn s5 (): void = let
  val @(kz, kb) = lit("a b")
  val @(vz, vb) = lit("three")
  val p = $KV.kv_put(kb, 3, vb, 5)
  val () = rel(vz, vb)
  val () = rel(kz, kb)
in $P.finish<$KV.kv_stored>(p, llam (a) => let
    val () = taken_stored("put", a)
  in s6() end) end

fn s4 (): void = let
  val @(kz, kb) = lit("a b")
  val p = $KV.kv_get(kb, 3)
  val () = rel(kz, kb)
in $P.finish<$KV.kv_lookup>(p, llam (a) => let
    val () = taken_lookup("get", a)
  in s5() end) end

fn s3 (): void = let
  val @(kz, kb) = lit("k2")
  val @(vz, vb) = lit("two")
  val p = $KV.kv_put(kb, 2, vb, 3)
  val () = rel(vz, vb)
  val () = rel(kz, kb)
in $P.finish<$KV.kv_stored>(p, llam (a) => let
    val () = taken_stored("put", a)
  in s4() end) end

fn s2 (): void = let
  val @(kz, kb) = lit("a b")
  val @(vz, vb) = lit("one")
  val p = $KV.kv_put(kb, 3, vb, 3)
  val () = rel(vz, vb)
  val () = rel(kz, kb)
in $P.finish<$KV.kv_stored>(p, llam (a) => let
    val () = taken_stored("put", a)
  in s3() end) end

fn s1 (): void = let
  val @(kz, kb) = lit("a b")
  val p = $KV.kv_get(kb, 3)
  val () = rel(kz, kb)
in $P.finish<$KV.kv_lookup>(p, llam (a) => let
    val () = taken_lookup("get", a)
  in s2() end) end

fn s0 (): void = let
  val @(kz, kb) = lit("x")
  val @(left, right) = $A.borrow_split<byte>(kz, kb, 0)
  val p = $KV.kv_list_keys(left, 0)
  val () = $A.drop<byte>(kz, $A.borrow_join<byte>(kz, left, right))
  val () = $A.free<byte>($A.thaw<byte>(kz))
in $P.finish<$KV.kv_lookup>(p, llam (a) => let
    val () = taken_lookup("keys all", a)
  in s1() end) end

implement main0 () = s0()
