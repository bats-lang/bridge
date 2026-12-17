#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload SE = "wasm.bats-packages.dev/bridge/src/storage_estimate.bats"
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"

fn free_text (t: $R.option([k:nat] $DC.dblob(k))): void =
  case+ t of ~$R.some(b) => $DC.blob_free(b) | ~$R.none() => ()

(* The estimate let go with the answer's text: the blob it keeps would leak *)
fn f (a: $SE.estimate_answer): void =
  case+ a of
  | ~$SE.EstimateIs(usage, quota, _) => let
      val () = $DC.blob_free(usage)
    in $DC.blob_free(quota) end
  | ~$SE.EstimateRefused(t) => free_text(t)
  | ~$SE.EstimateThrown(t) => free_text(t)
  | ~$SE.EstimateAnswerOdd(t) => free_text(t)
  | ~$SE.EstimateReadThrown(_, what, answer) => let
      val () = free_text(what)
    in free_text(answer) end
  | ~$SE.EstimateUnexpected(_, kept, usage, quota) => let
      val () = free_text(kept)
      val () = free_text(usage)
    in free_text(quota) end

fn g (): void =
  $P.finish<$SE.estimate_answer>($SE.storage_estimate_answer(), llam (a) => f(a))
