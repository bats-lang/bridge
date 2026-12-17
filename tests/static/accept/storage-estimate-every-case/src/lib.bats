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
   text, every raw text, and every presence answer *)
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
fn take_form (form: $SE.estimate_form): int =
  case+ form of
  | $SE.FormJson() => 1 | $SE.FormString() => 2 | $SE.FormType() => 3 | $SE.FormTypeKept() => 5

fn take_value (v: $SE.estimate_value): void = let
  val ~$SE.EstimateValue(kind, text) = v
  val _ = (case+ kind of
    | $SE.TypeUndefined() => 1 | $SE.TypeObject() => 2 | $SE.TypeBoolean() => 3
    | $SE.TypeNumber() => 4 | $SE.TypeBigint() => 5 | $SE.TypeString() => 6
    | $SE.TypeSymbol() => 7 | $SE.TypeFunction() => 8 | $SE.TypeOther() => 9): int
in
  case+ text of
  | ~$SE.TextWhole(form, b) => let val _ = take_form(form) in $DC.blob_free(b) end
  | ~$SE.TextCut(form, n, bytes) => let
      val _ = take_form(form)
      val _ = (n - 1048576): int
    in $A.free<byte>(bytes) end
  | ~$SE.TextUndefined() => ()
  | ~$SE.TextNotKept() => ()
end

fn take_raw (t: $R.option($SE.estimate_raw)): void =
  case+ t of
  | ~$R.none() => ()
  | ~$R.some(raw) => (case+ raw of
    | ~$SE.RawWhole(b) => $DC.blob_free(b)
    | ~$SE.RawCut(_, bytes) => $A.free<byte>(bytes))

fn estimated (a: $SE.estimate_answer): void =
  case+ a of
  | ~$SE.EstimateIs(usage, quota, answer) => let
      val _ = first_digit(usage)
      val _ = first_digit(quota)
      val () = $DC.blob_free(usage)
      val () = $DC.blob_free(quota)
    in take_value(answer) end
  | ~$SE.EstimateRefused(v) => take_value(v)
  | ~$SE.EstimateLookupThrown(v) => take_value(v)
  | ~$SE.EstimateThrown(v) => take_value(v)
  | ~$SE.EstimateNoPromise(v) => take_value(v)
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
      val () = take_raw(kept)
      val () = take_raw(usage)
    in take_raw(quota) end

fn ask (): void =
  case+ $SE.storage_estimate_available() of
  | ~$SE.EstimateAvailable() =>
    $P.finish<$SE.estimate_answer>($SE.storage_estimate_answer(), llam (a) => estimated(a))
  | ~$SE.EstimateNotAvailable() => ()
  | ~$SE.EstimatePresenceThrown(v) => take_value(v)
  | ~$SE.EstimatePresenceUnexpected(_, text) => take_raw(text)
