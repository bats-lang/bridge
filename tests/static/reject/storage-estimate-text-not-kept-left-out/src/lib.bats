#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload SE = "wasm.bats-packages.dev/bridge/src/storage_estimate.bats"
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"

fn free_text (t: $R.option([k:nat] $DC.dblob(k))): void =
  case+ t of ~$R.some(b) => $DC.blob_free(b) | ~$R.none() => ()

(* A value's text matched with the form of a text nothing of which could be
   kept left out: the app would not say that JS could keep nothing *)
fn h (v: $SE.estimate_value): void = let
  val ~$SE.EstimateValue(_, text) = v
in
  case+ text of
  | ~$SE.TextJson(b) => $DC.blob_free(b)
  | ~$SE.TextString(b) => $DC.blob_free(b)
  | ~$SE.TextType(b) => $DC.blob_free(b)
  | ~$SE.TextUndefined() => ()
  | ~$SE.TextTypeKept(b) => $DC.blob_free(b)
end

fn f (a: $SE.estimate_answer): void =
  case+ a of
  | ~$SE.EstimateRefused(v) => h(v)
  | ~$SE.EstimateIs(usage, quota, answer) => let
      val () = $DC.blob_free(usage)
      val () = $DC.blob_free(quota)
    in $SE.estimate_value_free(answer) end
  | ~$SE.EstimateThrown(v) => $SE.estimate_value_free(v)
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
      val () = free_text(kept)
      val () = free_text(usage)
    in free_text(quota) end

fn g (): void =
  $P.finish<$SE.estimate_answer>($SE.storage_estimate_answer(), llam (a) => f(a))
