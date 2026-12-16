#target wasm binary
#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload OU = "wasm.bats-packages.dev/bridge/src/outside.bats"
staload SO = "wasm.bats-packages.dev/bridge/src/store_outside.bats"
staload SF = "wasm.bats-packages.dev/bridge/src/store_file.bats"
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"
staload WI = "wasm.bats-packages.dev/bridge/src/window.bats"

(* An outside file kept in the app's files (bridge#339): the body of a GET (an
   outside file) is written under a key, read back, written under a key that
   names a parent directory, deleted twice and read again, each answer logged
   as its constructor with the text or the bytes it holds. A file read back is
   read with its OUTSIDE_READ proof, which file_store_outside takes again. The
   platform is check.mjs's stand-in for Filesystem, played in each way the
   plugin can answer *)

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

(* A file read back: its bytes read with the proof, logged, and kept again as an
   outside file by the proof (file_store_outside takes only OUTSIDE_READ cells) *)
fn say_file {n:pos | n <= 4096} (f: !$OU.infile_outside(n), n: int n): void = let
  val a = $A.alloc<byte>(n)
  val @(pfo, pfc, pflent | ba) = $OU.file_read_outside(f, 0, a, n)
  val @(fz, cb) = $A.barr_freeze(ba)
  val view = $A.cborrow_view(fz, cb)
  val () = $WI.log($WI.Info(), view, n)
  val () = $A.cborrow_view_drop(fz, view)
  val again = $OU.file_store_outside(pfo | cb, n)
  val () = (if $OU.file_size_outside(again) = n then say("read: kept again as outside bytes")
    else say("read: kept again, another size"))
  val () = $OU.file_close_outside(again)
  val () = $A.cborrow_drop(fz, cb)
  val back = $A.barr_to_arrx(pflent | $A.barr_thaw(fz))
in $A.free<byte>(back) end

(* The branch on the size is here, so the caller's file keeps its size in its type *)
fn say_found {n:nat} (f: !$OU.infile_outside(n)): void = let
  val n = $OU.file_size_outside(f)
in
  if n > 0 then (if n <= 4096 then say_file(f, n) else say("read: long"))
  else say("read: no bytes")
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

fn taken_read (a: $SO.store_read_outside_answer): void =
  case+ a of
  | ~$SO.StoreReadFoundOutside(f) => let
      val () = say("read: found")
      val () = say_found(f)
    in $OU.file_close_outside(f) end
  | ~$SO.StoreReadNoneOutside() => say("read: none")
  | ~$SO.StoreReadNotHereOutside() => say("read: not here")
  | ~$SO.StoreReadRejectedOutside(t) => say_text("read: rejected", t)
  | ~$SO.StoreReadThrownOutside(t) => say_text("read: thrown", t)
  | ~$SO.StoreReadUnexpectedOutside(code) =>
    (if code = 9 then say("read: unexpected code 9")
     else if code = 4242 then say("read: unexpected handle 4242")
     else say("read: unexpected other code"))

fn taken_delete (a: $SF.store_delete_answer): void =
  case+ a of
  | ~$SF.StoreDeleteDone() => say("delete: done")
  | ~$SF.StoreDeleteNone() => say("delete: none")
  | ~$SF.StoreDeleteNotHere() => say("delete: not here")
  | ~$SF.StoreDeleteRejected(t) => say_text("delete: rejected", t)
  | ~$SF.StoreDeleteThrown(t) => say_text("delete: thrown", t)
  | ~$SF.StoreDeleteUnexpected(code) =>
    (if code = 9 then say("delete: unexpected code 9") else say("delete: unexpected other code"))

fn s7 (): void = let
  val @(kz, kb) = lit("a b")
  val p = $SO.store_file_read_outside(kb, 3)
  val () = rel(kz, kb)
in $P.finish<$SO.store_read_outside_answer>(p, llam (a) => let
    val () = taken_read(a)
  in say("done") end) end

fn s6 (): void = let
  val @(kz, kb) = lit("a b")
  val p = $SO.store_file_delete_outside(kb, 3)
  val () = rel(kz, kb)
in $P.finish<$SF.store_delete_answer>(p, llam (a) => let
    val () = taken_delete(a)
  in s7() end) end

fn s5 (): void = let
  val @(kz, kb) = lit("a b")
  val p = $SO.store_file_delete_outside(kb, 3)
  val () = rel(kz, kb)
in $P.finish<$SF.store_delete_answer>(p, llam (a) => let
    val () = taken_delete(a)
  in s6() end) end

fn s4 {n:nat} (f: $OU.infile_outside(n)): void = let
  val @(kz, kb) = lit("../x")
  val p = $SO.store_file_write_outside(kb, 4, f)
  val () = rel(kz, kb)
  val () = $OU.file_close_outside(f)
in $P.finish<$SF.store_write_answer>(p, llam (a) => let
    val () = taken_write(a)
  in s5() end) end

fn s3 {n:nat} (f: $OU.infile_outside(n)): void = let
  val @(kz, kb) = lit("a b")
  val p = $SO.store_file_read_outside(kb, 3)
  val () = rel(kz, kb)
in $P.finish<$SO.store_read_outside_answer>(p, llam (a) => let
    val () = taken_read(a)
  in s4(f) end) end

fn s2 {n:nat} (f: $OU.infile_outside(n)): void = let
  val @(kz, kb) = lit("a b")
  val p = $SO.store_file_write_outside(kb, 3, f)
  val () = rel(kz, kb)
in $P.finish<$SF.store_write_answer>(p, llam (a) => let
    val () = taken_write(a)
  in s3(f) end) end

fn s1 {n:nat} (f: $OU.infile_outside(n)): void = let
  val @(kz, kb) = lit("a b")
  val p = $SO.store_file_read_outside(kb, 3)
  val () = rel(kz, kb)
in $P.finish<$SO.store_read_outside_answer>(p, llam (a) => let
    val () = taken_read(a)
  in s2(f) end) end

(* The body of a GET is an outside file: its bytes, read with the proof, are
   kept by file_store_outside *)
fn kept {k:nat} (b: $OU.dblob_outside(k)): void = let
  val m = $OU.blob_len_outside(b)
in
  if m > 0 then (if m <= 4096 then let
      val a = $A.alloc<byte>(m)
      val @(pfo, pfc, pflent | ba) = $OU.blob_read_outside(b, a, m)
      val @(fz, cb) = $A.barr_freeze(ba)
      val f = $OU.file_store_outside(pfo | cb, m)
      val () = $A.cborrow_drop(fz, cb)
      val back = $A.barr_to_arrx(pflent | $A.barr_thaw(fz))
      val () = $A.free<byte>(back)
      val () = $OU.blob_free_outside(b)
    in s1(f) end
    else let val () = say("fetch: long") in $OU.blob_free_outside(b) end)
  else let val () = say("fetch: empty") in $OU.blob_free_outside(b) end
end

implement main0 () = let
  val @(uz, ub) = lit("http://localhost/hello")
  val p = $OU.fetch_outside_answer(ub, 22)
  val () = rel(uz, ub)
in $P.finish<$OU.fetched_outside_answer>(p, llam (got) =>
  case+ got of
  | ~$OU.FetchBodyOutside(b) => kept(b)
  | ~$OU.FetchSchemeRefusedOutside(t) => say_text("fetch: scheme refused", t)
  | ~$OU.FetchFinalUrlRefusedOutside(t) => say_text("fetch: final url refused", t)
  | ~$OU.FetchNetworkFailedOutside(t) => say_text("fetch: network failed", t)
  | ~$OU.FetchThrownOutside(t) => say_text("fetch: thrown", t)
  | ~$OU.FetchUnexpectedOutside(_, t) => say_text("fetch: unexpected", t)) end
