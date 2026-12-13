#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.sats"
staload SF = "wasm.bats-packages.dev/bridge/src/store_file.sats"

fn free_text (t: $R.option([k:nat] $DC.dblob(k))): void =
  case+ t of ~$R.some(b) => $DC.blob_free(b) | ~$R.none() => ()

(* Every answer of the four calls taken apart in every case, each blob and text freed *)
fn taken_write (a: $SF.store_write_answer): void =
  case+ a of
  | ~$SF.StoreWriteDone() => ()
  | ~$SF.StoreWriteNotHere() => ()
  | ~$SF.StoreWriteRejected(t) => free_text(t)
  | ~$SF.StoreRenameRejected(t) => free_text(t)
  | ~$SF.StoreWriteThrown(t) => free_text(t)
  | ~$SF.StoreWriteUnexpected(_) => ()

fn taken_read (a: $SF.store_read_answer): void =
  case+ a of
  | ~$SF.StoreReadFound(b) => $DC.blob_free(b)
  | ~$SF.StoreReadNone() => ()
  | ~$SF.StoreReadNotHere() => ()
  | ~$SF.StoreReadEmpty() => ()
  | ~$SF.StoreReadRejected(t) => free_text(t)
  | ~$SF.StoreReadThrown(t) => free_text(t)
  | ~$SF.StoreReadUnexpected(_) => ()

fn taken_list (a: $SF.store_list_answer): void =
  case+ a of
  | ~$SF.StoreListFound(b) => $DC.blob_free(b)
  | ~$SF.StoreListNone() => ()
  | ~$SF.StoreListNotHere() => ()
  | ~$SF.StoreListEmpty() => ()
  | ~$SF.StoreListRejected(t) => free_text(t)
  | ~$SF.StoreListThrown(t) => free_text(t)
  | ~$SF.StoreListUnexpected(_) => ()

fn taken_delete (a: $SF.store_delete_answer): void =
  case+ a of
  | ~$SF.StoreDeleteDone() => ()
  | ~$SF.StoreDeleteNone() => ()
  | ~$SF.StoreDeleteNotHere() => ()
  | ~$SF.StoreDeleteRejected(t) => free_text(t)
  | ~$SF.StoreDeleteThrown(t) => free_text(t)
  | ~$SF.StoreDeleteUnexpected(_) => ()

fn f {lb:agz}{lc:agz}{n:pos} (name: !$A.borrow(byte, lb, n), bytes: !$A.borrow(byte, lc, n), n: int n): void = let
  val () = $P.finish<$SF.store_read_answer>($SF.store_file_read(name, n), llam (a) => taken_read(a))
  val () = $P.finish<$SF.store_delete_answer>($SF.store_file_delete(name, n), llam (a) => taken_delete(a))
  val () = $P.finish<$SF.store_write_answer>($SF.store_file_write(name, n, bytes, n), llam (a) => taken_write(a))
in $P.finish<$SF.store_list_answer>($SF.store_file_list(), llam (a) => taken_list(a)) end
