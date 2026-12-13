#include "share/atspre_staload.hats"
#use array as A
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.sats"
staload SF = "wasm.bats-packages.dev/bridge/src/store_file.sats"

fn free_text (t: $R.option([k:nat] $DC.dblob(k))): void =
  case+ t of ~$R.some(b) => $DC.blob_free(b) | ~$R.none() => ()

(* A rename the plugin rejected, let go with its text: the blob it keeps would leak *)
fn f (a: $SF.store_write_answer): void =
  case+ a of
  | ~$SF.StoreWriteDone() => ()
  | ~$SF.StoreWriteNotHere() => ()
  | ~$SF.StoreWriteRejected(t) => free_text(t)
  | ~$SF.StoreRenameRejected(_) => ()
  | ~$SF.StoreWriteThrown(t) => free_text(t)
  | ~$SF.StoreWriteUnexpected(_) => ()
