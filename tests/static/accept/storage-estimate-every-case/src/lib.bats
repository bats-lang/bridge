#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload SE = "wasm.bats-packages.dev/bridge/src/storage_estimate.bats"
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"

(* The storage's estimate (bridge#343): the answer matched with every
   constructor, the usage and the quota read as the digits they are, and
   every value an answer keeps taken with its typeof and the form of its
   text (estimate_value_free for one) *)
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

(* A value matched with every typeof and every form of its text *)
fn take_value (v: $SE.estimate_value): void = let
  val ~$SE.EstimateValue(kind, text) = v
  val _ = (case+ kind of
    | $SE.TypeUndefined() => 1 | $SE.TypeObject() => 2 | $SE.TypeBoolean() => 3
    | $SE.TypeNumber() => 4 | $SE.TypeBigint() => 5 | $SE.TypeString() => 6
    | $SE.TypeSymbol() => 7 | $SE.TypeFunction() => 8 | $SE.TypeOther() => 9): int
in
  case+ text of
  | ~$SE.TextJson(b) => $DC.blob_free(b)
  | ~$SE.TextString(b) => $DC.blob_free(b)
  | ~$SE.TextType(b) => $DC.blob_free(b)
  | ~$SE.TextUndefined() => ()
  | ~$SE.TextTypeKept(b) => $DC.blob_free(b)
  | ~$SE.TextNotKept() => ()
end

fn estimated (a: $SE.estimate_answer): void =
  case+ a of
  | ~$SE.EstimateIs(usage, quota, answer) => let
      val _ = first_digit(usage)
      val _ = first_digit(quota)
      val () = $DC.blob_free(usage)
      val () = $DC.blob_free(quota)
    in take_value(answer) end
  | ~$SE.EstimateRefused(v) => take_value(v)
  | ~$SE.EstimateThrown(v) => take_value(v)
  | ~$SE.EstimateAnswerOdd(answer, usage, quota) => let
      val () = take_value(answer)
      val () = take_value(usage)
    in $SE.estimate_value_free(quota) end
  | ~$SE.EstimateUsageThrown(answer, what) => let
      val () = take_value(answer)
    in take_value(what) end
  | ~$SE.EstimateQuotaThrown(answer, usage, what) => let
      val () = take_value(answer)
      val () = take_value(usage)
    in take_value(what) end
  | ~$SE.EstimateUnexpected(_, kept, usage, quota) => let
      val () = free_text(kept)
      val () = free_text(usage)
    in free_text(quota) end

fn ask (): void =
  if $SE.storage_estimate_available() then
    $P.finish<$SE.estimate_answer>($SE.storage_estimate_answer(), llam (a) => estimated(a))
  else ()
