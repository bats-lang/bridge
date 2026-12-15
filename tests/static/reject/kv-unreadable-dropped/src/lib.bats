#include "share/atspre_staload.hats"
#use array as A
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.sats"
staload KV = "wasm.bats-packages.dev/bridge/src/kv.sats"
staload IDB = "wasm.bats-packages.dev/bridge/src/idb.sats"

fn free_text (t: $R.option([k:nat] $DC.dblob(k))): void =
  case+ t of ~$R.some(b) => $DC.blob_free(b) | ~$R.none() => ()

(* A file's rejection let go with its text: the blob it keeps would leak *)
fn f (c: $KV.kv_cause): void =
  case+ c of
  | ~$KV.ViaIdb(i) => $IDB.unreadable_cause_free(i)
  | ~$KV.FileNotHere() => ()
  | ~$KV.FileEmpty() => ()
  | ~$KV.FileRejected(_) => ()
  | ~$KV.FileThrown(t) => free_text(t)
  | ~$KV.FileUnexpected(_) => ()
