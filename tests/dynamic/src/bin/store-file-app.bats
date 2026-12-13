#target wasm binary
#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload SF = "wasm.bats-packages.dev/bridge/src/store_file.bats"
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"
staload WI = "wasm.bats-packages.dev/bridge/src/window.bats"

(* The store files (bridge#327): a fixed sequence of calls, each answer logged
   as its constructor with the text or the bytes it holds. The platform is
   check.mjs's stand-in for Filesystem, played in each way the plugin can answer *)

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

fn taken_write (a: $SF.store_write_answer): void =
  case+ a of
  | ~$SF.StoreWriteDone() => say("write: done")
  | ~$SF.StoreWriteNotHere() => say("write: not here")
  | ~$SF.StoreWriteRejected(t) => say_text("write: rejected", t)
  | ~$SF.StoreRenameRejected(t) => say_text("write: rename rejected", t)
  | ~$SF.StoreWriteThrown(t) => say_text("write: thrown", t)
  | ~$SF.StoreWriteUnexpected(code) =>
    (if code = 9 then say("write: unexpected code 9") else say("write: unexpected other code"))

fn taken_read (a: $SF.store_read_answer): void =
  case+ a of
  | ~$SF.StoreReadFound(b) => let val () = say("read: found") in say_blob(b) end
  | ~$SF.StoreReadNone() => say("read: none")
  | ~$SF.StoreReadNotHere() => say("read: not here")
  | ~$SF.StoreReadEmpty() => say("read: empty")
  | ~$SF.StoreReadRejected(t) => say_text("read: rejected", t)
  | ~$SF.StoreReadThrown(t) => say_text("read: thrown", t)
  | ~$SF.StoreReadUnexpected(code) =>
    (if code = 9 then say("read: unexpected code 9")
     else if code = 4242 then say("read: unexpected handle 4242")
     else say("read: unexpected other code"))

fn taken_list (a: $SF.store_list_answer): void =
  case+ a of
  | ~$SF.StoreListFound(b) => let val () = say("list: found") in say_blob(b) end
  | ~$SF.StoreListNone() => say("list: none")
  | ~$SF.StoreListNotHere() => say("list: not here")
  | ~$SF.StoreListEmpty() => say("list: empty")
  | ~$SF.StoreListRejected(t) => say_text("list: rejected", t)
  | ~$SF.StoreListThrown(t) => say_text("list: thrown", t)
  | ~$SF.StoreListUnexpected(code) =>
    (if code = 9 then say("list: unexpected code 9") else say("list: unexpected other code"))

fn taken_delete (a: $SF.store_delete_answer): void =
  case+ a of
  | ~$SF.StoreDeleteDone() => say("delete: done")
  | ~$SF.StoreDeleteNone() => say("delete: none")
  | ~$SF.StoreDeleteNotHere() => say("delete: not here")
  | ~$SF.StoreDeleteRejected(t) => say_text("delete: rejected", t)
  | ~$SF.StoreDeleteThrown(t) => say_text("delete: thrown", t)
  | ~$SF.StoreDeleteUnexpected(code) =>
    (if code = 9 then say("delete: unexpected code 9") else say("delete: unexpected other code"))

(* Two calls made at once: the write is made first and the listing second,
   and the listing must see the file, whatever the write takes (the queue,
   keyword: store-queue) *)
fn s13 (): void = let
  val @(kz, kb) = lit("c")
  val @(vz, vb) = lit("v")
  val w = $SF.store_file_write(kb, 1, vb, 1)
  val l = $SF.store_file_list()
  val () = rel(vz, vb)
  val () = rel(kz, kb)
in $P.finish<$SF.store_write_answer>(w, llam (a) => let
    val () = taken_write(a)
  in $P.finish<$SF.store_list_answer>(l, llam (b) => taken_list(b)) end) end

fn s12 (): void =
  $P.finish<$SF.store_list_answer>($SF.store_file_list(), llam (a) => let
    val () = taken_list(a)
  in s13() end)

fn s11 (): void = let
  val @(kz, kb) = lit("../x")
  val p = $SF.store_file_delete(kb, 4)
  val () = rel(kz, kb)
in $P.finish<$SF.store_delete_answer>(p, llam (a) => let
    val () = taken_delete(a)
  in s12() end) end

fn s10 (): void = let
  val @(kz, kb) = lit("a b")
  val p = $SF.store_file_read(kb, 3)
  val () = rel(kz, kb)
in $P.finish<$SF.store_read_answer>(p, llam (a) => let
    val () = taken_read(a)
  in s11() end) end

fn s9 (): void = let
  val @(kz, kb) = lit("a b")
  val p = $SF.store_file_delete(kb, 3)
  val () = rel(kz, kb)
in $P.finish<$SF.store_delete_answer>(p, llam (a) => let
    val () = taken_delete(a)
  in s10() end) end

fn s8 (): void = let
  val @(kz, kb) = lit("a b")
  val p = $SF.store_file_delete(kb, 3)
  val () = rel(kz, kb)
in $P.finish<$SF.store_delete_answer>(p, llam (a) => let
    val () = taken_delete(a)
  in s9() end) end

fn s7 (): void =
  $P.finish<$SF.store_list_answer>($SF.store_file_list(), llam (a) => let
    val () = taken_list(a)
  in s8() end)

fn s6 (): void = let
  val @(kz, kb) = lit("a b")
  val p = $SF.store_file_read(kb, 3)
  val () = rel(kz, kb)
in $P.finish<$SF.store_read_answer>(p, llam (a) => let
    val () = taken_read(a)
  in s7() end) end

fn s5 (): void = let
  val @(kz, kb) = lit("a b")
  val @(vz, vb) = lit("two")
  val p = $SF.store_file_write(kb, 3, vb, 3)
  val () = rel(vz, vb)
  val () = rel(kz, kb)
in $P.finish<$SF.store_write_answer>(p, llam (a) => let
    val () = taken_write(a)
  in s6() end) end

fn s4 (): void = let
  val @(kz, kb) = lit("a b")
  val p = $SF.store_file_read(kb, 3)
  val () = rel(kz, kb)
in $P.finish<$SF.store_read_answer>(p, llam (a) => let
    val () = taken_read(a)
  in s5() end) end

fn s3 (): void = let
  val @(kz, kb) = lit("../x")
  val @(vz, vb) = lit("x")
  val p = $SF.store_file_write(kb, 4, vb, 1)
  val () = rel(vz, vb)
  val () = rel(kz, kb)
in $P.finish<$SF.store_write_answer>(p, llam (a) => let
    val () = taken_write(a)
  in s4() end) end

fn s2 (): void = let
  val @(kz, kb) = lit("a b")
  val @(vz, vb) = lit("one")
  val p = $SF.store_file_write(kb, 3, vb, 3)
  val () = rel(vz, vb)
  val () = rel(kz, kb)
in $P.finish<$SF.store_write_answer>(p, llam (a) => let
    val () = taken_write(a)
  in s3() end) end

fn s1 (): void = let
  val @(kz, kb) = lit("a b")
  val p = $SF.store_file_read(kb, 3)
  val () = rel(kz, kb)
in $P.finish<$SF.store_read_answer>(p, llam (a) => let
    val () = taken_read(a)
  in s2() end) end

fn s0 (): void =
  $P.finish<$SF.store_list_answer>($SF.store_file_list(), llam (a) => let
    val () = taken_list(a)
  in s1() end)

implement main0 () = s0()
