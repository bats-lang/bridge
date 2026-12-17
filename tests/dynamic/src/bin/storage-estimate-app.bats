#target wasm binary
#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload SE = "wasm.bats-packages.dev/bridge/src/storage_estimate.bats"
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"
staload WI = "wasm.bats-packages.dev/bridge/src/window.bats"

(* The storage's estimate (bridge#343): the app says whether
   navigator.storage.estimate is there, asks for the estimate when it is, and
   logs the answer as its constructor with the digits and every value it
   holds (its typeof, the form of its text and the text), then done. check.mjs plays estimate in each way it can answer *)

fn exact {n:pos | n < 256} (s: string n): [l:agz] $A.arr(byte, l, n) = let
  val n = g1u2i(string1_length(s))
  val a = $A.alloc<byte>(n)
  val () = $A.write_text(a, 0, $A.text_lit(s), n)
in a end

fn say {n:pos | n < 256} (line: string n): void = let
  val @(fz, b) = $A.freeze<byte>(exact(line))
  val () = $WI.log($WI.Info(), b, g1u2i(string1_length(line)))
  val () = $A.drop<byte>(fz, b)
in $A.free<byte>($A.thaw<byte>(fz)) end

(* A count as its decimal digits, the next log line *)
fun put_digits {l:agz}{at:pos | at <= 16} .<at>.
  (out: !$A.arr(byte, l, 16), at: int at, k: int): [r:nat | r < at] int r = let
  val () = $A.set<byte>(out, at - 1, int2byte0(48 + k - (k / 10) * 10))
in if k >= 10 then (if at > 1 then put_digits(out, at - 1, k / 10) else at - 1) else at - 1 end

fn say_count (k: int): void = let
  val out = $A.alloc<byte>(16)
  val first = put_digits(out, 16, k)
  val @(fz, b) = $A.freeze<byte>(out)
  val @(left, right) = $A.borrow_split<byte>(fz, b, first)
  val () = $WI.log($WI.Info(), right, 16 - first)
  val () = $A.drop<byte>(fz, $A.borrow_join<byte>(fz, left, right))
in $A.free<byte>($A.thaw<byte>(fz)) end

(* The bytes of a blob as the next log line, and freed; a long one as its
   length and its first 64 bytes *)
fn say_blob {k:nat} (blob: $DC.dblob(k)): void = let
  val k = $DC.blob_len(blob)
in
  if k > 0 then (if k <= 4096 then let
      val out = $A.alloc<byte>(k)
      val () = $DC.blob_read(blob, 0, out, k)
      val @(fz, b) = $A.freeze<byte>(out)
      val () = $WI.log($WI.Info(), b, k)
      val () = $A.drop<byte>(fz, b)
      val () = $A.free<byte>($A.thaw<byte>(fz))
    in $DC.blob_free(blob) end
    else let
      val () = say("text: long, bytes:")
      val () = say_count(k)
      val out = $A.alloc<byte>(64)
      val () = $DC.blob_read(blob, 0, out, 64)
      val @(fz, b) = $A.freeze<byte>(out)
      val () = $WI.log($WI.Info(), b, 64)
      val () = $A.drop<byte>(fz, b)
      val () = $A.free<byte>($A.thaw<byte>(fz))
    in $DC.blob_free(blob) end)
  else let val () = say("text: empty") in $DC.blob_free(blob) end
end

(* The first 64 bytes of a text cut at 1 MiB, and its length; the bytes freed *)
fn say_cut {l:agz} (n: int, bytes: $A.arr(byte, l, 1048576)): void = let
  val () = say("text: cut at 1 MiB, length:")
  val () = say_count(n)
  val @(fz, b) = $A.freeze<byte>(bytes)
  val @(left, right) = $A.borrow_split<byte>(fz, b, 64)
  val () = $WI.log($WI.Info(), left, 64)
  val () = $A.drop<byte>(fz, $A.borrow_join<byte>(fz, left, right))
in $A.free<byte>($A.thaw<byte>(fz)) end

fn say_raw (t: $R.option($SE.estimate_raw)): void =
  case+ t of
  | ~$R.none() => say("text: none")
  | ~$R.some(raw) => (case+ raw of
    | ~$SE.RawWhole(blob) => say_blob(blob)
    | ~$SE.RawCut(n, bytes) => say_cut(n, bytes))

fn say_form (form: $SE.estimate_form): void =
  case+ form of
  | $SE.FormJson() => say("as JSON:")
  | $SE.FormString() => say("as String:")
  | $SE.FormType() => say("as its typeof:")
  | $SE.FormTypeKept() => say("text not kept, its typeof:")

(* A value JS wrote down: its typeof, then the form of its text and the text *)
fn say_value (v: $SE.estimate_value): void = let
  val ~$SE.EstimateValue(kind, text) = v
  val () = (case+ kind of
    | $SE.TypeUndefined() => say("typeof: undefined")
    | $SE.TypeObject() => say("typeof: object")
    | $SE.TypeBoolean() => say("typeof: boolean")
    | $SE.TypeNumber() => say("typeof: number")
    | $SE.TypeBigint() => say("typeof: bigint")
    | $SE.TypeString() => say("typeof: string")
    | $SE.TypeSymbol() => say("typeof: symbol")
    | $SE.TypeFunction() => say("typeof: function")
    | $SE.TypeOther() => say("typeof: another"))
in
  case+ text of
  | ~$SE.TextWhole(form, blob) => let val () = say_form(form) in say_blob(blob) end
  | ~$SE.TextCut(form, n, bytes) => let val () = say_form(form) in say_cut(n, bytes) end
  | ~$SE.TextUndefined() => say("undefined, no text")
  | ~$SE.TextNotKept() => say("nothing kept")
end

fn taken (a: $SE.estimate_answer): void =
  case+ a of
  | ~$SE.EstimateIs(usage, quota, answer) => let
      val () = say("estimate: is")
      val () = say("usage:")
      val () = say_blob(usage)
      val () = say("quota:")
      val () = say_blob(quota)
      val () = say("answer:")
    in say_value(answer) end
  | ~$SE.EstimateRefused(v) => let val () = say("estimate: refused") in say_value(v) end
  | ~$SE.EstimateLookupThrown(v) => let val () = say("estimate: looking estimate up threw") in say_value(v) end
  | ~$SE.EstimateThrown(v) => let val () = say("estimate: thrown") in say_value(v) end
  | ~$SE.EstimateNoPromise(v) => let val () = say("estimate: no promise") in say_value(v) end
  | ~$SE.EstimateAnswerOdd(answer, usage, quota) => let
      val () = say("estimate: odd")
      val () = say("answer:")
      val () = say_value(answer)
      val () = say("usage:")
      val () = say_value(usage)
      val () = say("quota:")
    in say_value(quota) end
  | ~$SE.EstimateUsageThrown(answer, what) => let
      val () = say("estimate: reading usage threw")
      val () = say_value(what)
      val () = say("answer:")
    in say_value(answer) end
  | ~$SE.EstimateQuotaThrown(answer, usage, what) => let
      val () = say("estimate: reading quota threw")
      val () = say_value(what)
      val () = say("answer:")
      val () = say_value(answer)
      val () = say("usage:")
    in say_value(usage) end
  | ~$SE.EstimateUnexpected(code, kept, usage, quota) => let
      val () = say("estimate: unexpected, code:")
      val () = (if code >= 0 then say_count(code) else say("negative"))
      val () = say("kept:")
      val () = say_raw(kept)
      val () = say("usage kept:")
      val () = say_raw(usage)
      val () = say("quota kept:")
    in say_raw(quota) end

fn ask (): void =
  $P.finish<$SE.estimate_answer>($SE.storage_estimate_answer(), llam (a) => let
    val () = taken(a)
  in say("done") end)

implement main0 () =
  case+ $SE.storage_estimate_available() of
  | ~$SE.EstimateAvailable() => let val () = say("available") in ask() end
  | ~$SE.EstimateNotAvailable() => let val () = say("not available") in say("done") end
  | ~$SE.EstimatePresenceThrown(v) => let
      val () = say("presence: the lookup threw")
      val () = say_value(v)
    in say("done") end
  | ~$SE.EstimatePresenceUnexpected(code, text) => let
      val () = say("presence: unexpected, code:")
      val () = (if code >= 0 then say_count(code) else say("negative"))
      val () = say_raw(text)
    in say("done") end
