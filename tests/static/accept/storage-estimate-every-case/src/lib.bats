#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload SE = "wasm.bats-packages.dev/bridge/src/storage_estimate.bats"
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"

(* The storage's estimate (bridge#343): the answer matched with every
   constructor, the usage and the quota read as the digits they are, and
   every text an answer keeps taken *)
fn free_text (t: $R.option([k:nat] $DC.dblob(k))): void =
  case+ t of ~$R.some(b) => $DC.blob_free(b) | ~$R.none() => ()

fn first_digit {k:nat} (digits: !$DC.dblob(k)): int = let
  val k = $DC.blob_len(digits)
in
  if k >= 1 then let
      val out = $A.alloc<byte>(1)
      val () = $DC.blob_read(digits, 0, out, 1)
      val d = byte2int0($A.get<byte>(out, 0)) - 48
      val () = $A.free<byte>(out)
    in d end
  else ~1
end

fn estimated (a: $SE.estimate_answer): void =
  case+ a of
  | ~$SE.EstimateIs(usage, quota, answer) => let
      val _ = first_digit(usage)
      val _ = first_digit(quota)
      val () = $DC.blob_free(usage)
      val () = $DC.blob_free(quota)
    in free_text(answer) end
  | ~$SE.EstimateRefused(t) => free_text(t)
  | ~$SE.EstimateThrown(t) => free_text(t)
  | ~$SE.EstimateAnswerOdd(t) => free_text(t)
  | ~$SE.EstimateReadThrown(field, what, answer) => let
      val () = (case+ field of $SE.EstimateUsage() => () | $SE.EstimateQuota() => ())
      val () = free_text(what)
    in free_text(answer) end
  | ~$SE.EstimateUnexpected(_, kept, usage, quota) => let
      val () = free_text(kept)
      val () = free_text(usage)
    in free_text(quota) end

fn ask (): void =
  if $SE.storage_estimate_available() then
    $P.finish<$SE.estimate_answer>($SE.storage_estimate_answer(), llam (a) => estimated(a))
  else ()
