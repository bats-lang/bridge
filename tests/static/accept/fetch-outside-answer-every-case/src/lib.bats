#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.sats"
staload OU = "wasm.bats-packages.dev/bridge/src/outside.sats"

fn free_text (t: $R.option([k:nat] $DC.dblob(k))): void =
  case+ t of ~$R.some(b) => $DC.blob_free(b) | ~$R.none() => ()

(* An answer taken apart in every case, each body and text freed *)
fn taken (a: $OU.fetched_outside_answer): void =
  case+ a of
  | ~$OU.FetchBodyOutside(b) => $OU.blob_free_outside(b)
  | ~$OU.FetchSchemeRefusedOutside(t) => free_text(t)
  | ~$OU.FetchFinalUrlRefusedOutside(t) => free_text(t)
  | ~$OU.FetchNetworkFailedOutside(t) => free_text(t)
  | ~$OU.FetchThrownOutside(t) => free_text(t)
  | ~$OU.FetchUnexpectedOutside(_, t) => free_text(t)

fn f {lb:agz}{n:pos} (url: !$A.borrow(byte, lb, n), n: int n): void =
  $P.finish<$OU.fetched_outside_answer>($OU.fetch_outside_answer(url, n), llam (a) => taken(a))
