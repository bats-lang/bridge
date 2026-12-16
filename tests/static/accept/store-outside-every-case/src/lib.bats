#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload OU = "wasm.bats-packages.dev/bridge/src/outside.bats"
staload SO = "wasm.bats-packages.dev/bridge/src/store_outside.bats"
staload SF = "wasm.bats-packages.dev/bridge/src/store_file.bats"
staload BC = "wasm.bats-packages.dev/bridge/src/book_content.bats"
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"

(* An outside file kept in the app's files (bridge#339): the write, the read and
   the delete each matched with every constructor, and a file read back is read
   whole with OUTSIDE_READ, which a sheet piece takes *)
fn free_text (t: $R.option([k:nat] $DC.dblob(k))): void =
  case+ t of ~$R.some(b) => $DC.blob_free(b) | ~$R.none() => ()

fn written (a: $SF.store_write_answer): void =
  case+ a of
  | ~$SF.StoreWriteDone() => ()
  | ~$SF.StoreWriteNotHere() => ()
  | ~$SF.StoreWriteRejected(t) => free_text(t)
  | ~$SF.StoreRenameRejected(t) => free_text(t)
  | ~$SF.StoreWriteThrown(t) => free_text(t)
  | ~$SF.StoreWriteUnexpected(_) => ()

fn deleted (a: $SF.store_delete_answer): void =
  case+ a of
  | ~$SF.StoreDeleteDone() => ()
  | ~$SF.StoreDeleteNone() => ()
  | ~$SF.StoreDeleteNotHere() => ()
  | ~$SF.StoreDeleteRejected(t) => free_text(t)
  | ~$SF.StoreDeleteThrown(t) => free_text(t)
  | ~$SF.StoreDeleteUnexpected(_) => ()

fn piece {n:pos | n <= 1048576}{lc:agz}
  (file: !$OU.infile_outside(n), n: int n, container: !$A.borrow(byte, lc, 1)): void = let
  val a = $A.alloc<byte>(n)
  val @(pfo, pfc, pflent | ba) = $OU.file_read_outside(file, 0, a, n)
  val @(fz, cb) = $A.barr_freeze(ba)
  val s = $BC.book_stream_new()
  val () = $BC.book_sheet_span(pfo | s, container, 1, cb, 0, 1)
  val () = $BC.book_stream_free(s)
  val () = $A.cborrow_drop(fz, cb)
  val back = $A.barr_to_arrx(pflent | $A.barr_thaw(fz))
in $A.free<byte>(back) end

(* A file of 1 to 1048576 bytes read whole; the branch is here, so the caller's
   file keeps its size in its type *)
fn whole {n:nat}{lc:agz} (file: !$OU.infile_outside(n), container: !$A.borrow(byte, lc, 1)): void = let
  val n = $OU.file_size_outside(file)
in if n > 0 then (if n <= 1048576 then piece(file, n, container) else ()) else () end

fn read {lc:agz} (a: $SO.store_read_outside_answer, container: !$A.borrow(byte, lc, 1)): void =
  case+ a of
  | ~$SO.StoreReadFoundOutside(f) => let
      val () = whole(f, container)
    in $OU.file_close_outside(f) end
  | ~$SO.StoreReadNoneOutside() => ()
  | ~$SO.StoreReadNotHereOutside() => ()
  | ~$SO.StoreReadRejectedOutside(t) => free_text(t)
  | ~$SO.StoreReadThrownOutside(t) => free_text(t)
  | ~$SO.StoreReadUnexpectedOutside(_) => ()

fn keep {lk:agz}{nk:pos}{n:nat}
  (key: !$A.borrow(byte, lk, nk), nk: int nk, f: !$OU.infile_outside(n)): void =
  $P.finish<$SF.store_write_answer>($SO.store_file_write_outside(key, nk, f), llam (a) => written(a))

fn back {lk:agz}{nk:pos}(key: !$A.borrow(byte, lk, nk), nk: int nk): void =
  $P.finish<$SO.store_read_outside_answer>($SO.store_file_read_outside(key, nk), llam (a) => let
    val c = $A.alloc<byte>(1)
    val @(cz, cb) = $A.freeze<byte>(c)
    val () = read(a, cb)
    val () = $A.drop<byte>(cz, cb)
  in $A.free<byte>($A.thaw<byte>(cz)) end)

fn gone {lk:agz}{nk:pos}(key: !$A.borrow(byte, lk, nk), nk: int nk): void =
  $P.finish<$SF.store_delete_answer>($SO.store_file_delete_outside(key, nk), llam (a) => deleted(a))
