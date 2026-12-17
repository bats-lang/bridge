#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload SE = "wasm.bats-packages.dev/bridge/src/storage_estimate.bats"
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"

fn free_raw (t: $R.option($SE.estimate_raw)): void =
  case+ t of ~$R.some(r) => $SE.estimate_raw_free(r) | ~$R.none() => ()

(* A cut text's length taken for one within the cap: it is over 1 MiB by its
   type *)
fn within {t:int | t <= 1048576} (n: int t): int = n

fn h (v: $SE.estimate_value): void = let
  val ~$SE.EstimateValue(_, text) = v
in
  case+ text of
  | ~$SE.TextWhole(_, b) => $DC.blob_free(b)
  | ~$SE.TextCut(_, n, bytes) => let val _ = within(n) in $A.free<byte>(bytes) end
  | ~$SE.TextUndefined() => ()
  | ~$SE.TextNotKept() => ()
end

fn f (a: $SE.estimate_answer): void =
  case+ a of
  | ~$SE.EstimateIs(usage, quota, answer) => let
      val () = $DC.blob_free(usage)
      val () = $DC.blob_free(quota)
    in $SE.estimate_value_free(answer) end
  | ~$SE.EstimateRefused(v) => h(v)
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
  | ~$SE.EstimateUnexpected(_, kept, usage, quota) => let
      val () = free_raw(kept)
      val () = free_raw(usage)
    in free_raw(quota) end

fn g (): void =
  $P.finish<$SE.estimate_answer>($SE.storage_estimate_answer(), llam (a) => f(a))
