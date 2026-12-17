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
   logs the answer as its constructor with the digits and every text it
   holds, then done. check.mjs plays estimate in each way it can answer *)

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

(* The bytes of a blob as the next log line, and freed *)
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
    else let val () = say("text: long") in $DC.blob_free(blob) end)
  else let val () = say("text: empty") in $DC.blob_free(blob) end
end

fn say_text (t: $R.option([k:nat] $DC.dblob(k))): void =
  case+ t of ~$R.none() => say("text: none") | ~$R.some(text) => say_blob(text)

fn taken (a: $SE.estimate_answer): void =
  case+ a of
  | ~$SE.EstimateIs(usage, quota, answer) => let
      val () = say("estimate: is")
      val () = say("usage:")
      val () = say_blob(usage)
      val () = say("quota:")
      val () = say_blob(quota)
      val () = say("answer:")
    in say_text(answer) end
  | ~$SE.EstimateRefused(t) => let val () = say("estimate: refused") in say_text(t) end
  | ~$SE.EstimateThrown(t) => let val () = say("estimate: thrown") in say_text(t) end
  | ~$SE.EstimateAnswerOdd(t) => let val () = say("estimate: odd") in say_text(t) end
  | ~$SE.EstimateReadThrown(field, what, answer) => let
      val () = (case+ field of
        | $SE.EstimateUsage() => say("estimate: reading usage threw")
        | $SE.EstimateQuota() => say("estimate: reading quota threw"))
      val () = say_text(what)
      val () = say("answer:")
    in say_text(answer) end
  | ~$SE.EstimateUnexpected(code, kept, usage, quota) => let
      val () = if code = 9 then say("estimate: unexpected, code 9") else say("estimate: unexpected, code other")
      val () = say("kept:")
      val () = say_text(kept)
      val () = say("usage kept:")
      val () = say_text(usage)
      val () = say("quota kept:")
    in say_text(quota) end

implement main0 () =
  if $SE.storage_estimate_available() then let
      val () = say("available")
    in $P.finish<$SE.estimate_answer>($SE.storage_estimate_answer(), llam (a) => let
        val () = taken(a)
      in say("done") end) end
  else let val () = say("not available") in say("done") end
