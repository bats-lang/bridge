#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload SE = "wasm.bats-packages.dev/bridge/src/storage_estimate.bats"
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"

fn free_raw (t: $R.option($SE.estimate_raw)): void =
  case+ t of ~$R.some(r) => $SE.estimate_raw_free(r) | ~$R.none() => ()

(* A presence check with its lookup that threw left out: the app would not say
   what threw *)
fn f (p: $SE.estimate_presence): void =
  case+ p of
  | ~$SE.EstimateAvailable() => ()
  | ~$SE.EstimateNotAvailable() => ()
  | ~$SE.EstimatePresenceUnexpected(_, text) => free_raw(text)

fn g (): void = f($SE.storage_estimate_available())
