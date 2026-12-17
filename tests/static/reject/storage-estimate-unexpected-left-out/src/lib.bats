#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload SE = "wasm.bats-packages.dev/bridge/src/storage_estimate.bats"
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"

fn free_raw (t: $R.option($SE.estimate_raw)): void =
  case+ t of ~$R.some(r) => $SE.estimate_raw_free(r) | ~$R.none() => ()

(* An estimate with the answer JS never gives left out: the app would not say
   that the estimate came back as something it cannot use *)
fn f (a: $SE.estimate_answer): void =
  case+ a of
  | ~$SE.EstimateIs(usage, quota, answer) => let
      val () = $DC.blob_free(usage)
      val () = $DC.blob_free(quota)
    in $SE.estimate_value_free(answer) end
  | ~$SE.EstimateRefused(v) => $SE.estimate_value_free(v)
  | ~$SE.EstimateLookupThrown(v) => $SE.estimate_value_free(v)
  | ~$SE.EstimateThrown(v) => $SE.estimate_value_free(v)
  | ~$SE.EstimateNoPromise(v) => $SE.estimate_value_free(v)
  | ~$SE.EstimateAnswerOdd(answer, usage, quota) => let
      val () = $SE.estimate_value_free(answer)
      val () = $SE.estimate_value_free(usage)
    in $SE.estimate_value_free(quota) end
  | ~$SE.EstimateUsageThrown(answer, what) => let
      val () = $SE.estimate_value_free(answer)
    in $SE.estimate_value_free(what) end
  | ~$SE.EstimateQuotaThrown(answer, usage, what) => let
      val () = $SE.estimate_value_free(answer)
      val () = $SE.estimate_value_free(usage)
    in $SE.estimate_value_free(what) end

fn g (): void =
  $P.finish<$SE.estimate_answer>($SE.storage_estimate_answer(), llam (a) => f(a))
