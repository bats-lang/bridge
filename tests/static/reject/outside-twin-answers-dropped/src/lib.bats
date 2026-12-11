#include "share/atspre_staload.hats"
#use array as A
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.sats"
staload OU = "wasm.bats-packages.dev/bridge/src/outside.sats"

fn free_text (t: $R.option([k:nat] $DC.dblob(k))): void =
  case+ t of ~$R.some(b) => $DC.blob_free(b) | ~$R.none() => ()

(* A failed read let go with its text: the blob it keeps would leak *)
fn f (a: $OU.file_lookup_outside_answer): void =
  case+ a of
  | ~$OU.LookupFileOutside(file) => $OU.file_close_outside(file)
  | ~$OU.LookupNothingOutside() => ()
  | ~$OU.LookupNoDatabaseOutside(t) => free_text(t)
  | ~$OU.LookupReadFailedOutside(_) => ()
  | ~$OU.LookupThrownOutside(t) => free_text(t)
  | ~$OU.LookupUnexpectedOutside(_, t) => free_text(t)
