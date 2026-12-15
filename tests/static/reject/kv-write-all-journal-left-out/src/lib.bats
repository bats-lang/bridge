#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.sats"
staload KV = "wasm.bats-packages.dev/bridge/src/kv.sats"

fn free_text (t: $R.option([k:nat] $DC.dblob(k))): void =
  case+ t of ~$R.some(b) => $DC.blob_free(b) | ~$R.none() => ()

(* A batch's answer with the journal that is no batch left out: the app would not say why nothing was written *)
fn f (a: $KV.kv_stored): void =
  case+ a of
  | ~$KV.KvStored() => ()
  | ~$KV.KvNotStoredIdb() => ()
  | ~$KV.KvWriteNotHere() => ()
  | ~$KV.KvWriteRejected(t) => free_text(t)
  | ~$KV.KvRenameRejected(t) => free_text(t)
  | ~$KV.KvWriteThrown(t) => free_text(t)
  | ~$KV.KvBatchMalformed() => ()
  | ~$KV.KvWriteUnexpected(_) => ()

fn g {lb:agz}{n:nat} (batch: !$A.borrow(byte, lb, n), n: int n): void =
  $P.finish<$KV.kv_stored>($KV.kv_write_all(batch, n), llam (a) => f(a))
