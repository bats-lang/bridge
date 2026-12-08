#target wasm binary
#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload OU = "wasm.bats-packages.dev/bridge/src/outside.bats"
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"
staload WI = "wasm.bats-packages.dev/bridge/src/window.bats"

(* fetch_outside_answer (bridge#280): each URL is asked of the old form
   (fetch_outside, kept as it was) and of the answer form, and each answer is
   logged as its constructor, with the text JS wrote when it wrote one *)

fn exact {n:pos | n < 256} (s: string n): [l:agz] $A.arr(byte, l, n) = let
  val n = g1u2i(string1_length(s))
  val a = $A.alloc<byte>(n)
  val () = $A.write_text(a, 0, $A.text_lit(s), n)
in a end

fn lit {n:pos | n < 256} (s: string n): [l:agz] @($A.frozen(byte, l, n, 1), $A.borrow(byte, l, n)) =
  $A.freeze<byte>(exact(s))

fn rel {l:agz}{n:nat} (fz: $A.frozen(byte, l, n, 1), b: $A.borrow(byte, l, n)): void = let
  val () = $A.drop<byte>(fz, b)
in $A.free<byte>($A.thaw<byte>(fz)) end

fn say {n:pos | n < 256} (line: string n): void = let
  val @(fz, b) = lit(line)
  val () = $WI.log($WI.Info(), b, g1u2i(string1_length(line)))
in rel(fz, b) end

(* The text JS wrote, as the next log line (none, or the bytes as they are), and freed *)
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

fn say_text {n:pos | n < 256} (label: string n, text: $R.option([k:nat] $DC.dblob(k))): void = let
  val () = say(label)
in
  case+ text of
  | ~$R.none() => say("text: none")
  | ~$R.some(blob) => say_blob(blob)
end

fn taken (a: $OU.fetched_outside_answer): void =
  case+ a of
  | ~$OU.FetchBodyOutside(b) => let val () = say("answer: body") in $OU.blob_free_outside(b) end
  | ~$OU.FetchSchemeRefusedOutside(t) => say_text("answer: scheme refused", t)
  | ~$OU.FetchFinalUrlRefusedOutside(t) => say_text("answer: final URL refused", t)
  | ~$OU.FetchNetworkFailedOutside(t) => say_text("answer: network failed", t)
  | ~$OU.FetchThrownOutside(t) => say_text("answer: thrown", t)
  | ~$OU.FetchUnexpectedOutside(code, t) => let
      val () = (if code = 9 then say("answer: unexpected code 9")
                else if code = 4242 then say("answer: unexpected handle 4242")
                else say("answer: unexpected other code"))
    in say_text("answer: unexpected text", t) end

fn ask {n:pos | n < 256} (url: string n): void = let
  val @(uz, ub) = lit(url)
  val old = $OU.fetch_outside(ub, g1u2i(string1_length(url)))
  val fresh = $OU.fetch_outside_answer(ub, g1u2i(string1_length(url)))
  val () = rel(uz, ub)
in $P.finish<$OU.fetched_outside>(old, llam (got) => let
  val () = say(url)
  val () = (case+ got of
    | ~$OU.FetchedOutside(b) => let val () = say("old: body") in $OU.blob_free_outside(b) end
    | ~$OU.NotFetchedOutside() => say("old: none"))
in $P.finish<$OU.fetched_outside_answer>(fresh, llam (a) => taken(a)) end) end

implement main0 () = let
  val () = ask("http://localhost/hello")
  val () = ask("javascript:go()")
  val () = ask("data:text/plain,hello")
  val () = ask("http://localhost/to-data")
  val () = ask("http://localhost/no-url")
  val () = ask("http://localhost/refused")
in ask("http://") end
