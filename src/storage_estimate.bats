(* storage_estimate -- the storage's estimate: navigator.storage.estimate()
   (bridge#343; keyword: storage-estimate)

   The bytes the origin uses and the most it may use, as the platform
   estimates them (StorageManager.estimate(): a promise of a StorageEstimate,
   whose usage and quota are numbers of bytes). JS writes down what came back
   and decides nothing; Bats decodes it once, here: a usage and a quota that
   JSON writes as digits (a whole number, at least 0) are the estimate, given
   as their digits, since bytes go past 2^31. Any other answer, a rejection, a
   throw and a code JS never gives are each their own outcome. What is done
   with the numbers (quire#1479's failure report) is the app's.

   A module of its own, beside storage.bats, because it adds imports to the
   wasm module (the bridge forms produce_bridge_storage_estimate and
   produce_bridge_app_storage_estimate carry them): a dependent that stages
   storage.bats with a bridge form made before it must still instantiate (the
   overlap rule of repository-prototype's CLAUDE.md). *)

#include "share/atspre_staload.hats"
staload "./decompress.bats"

#use array as A
#use promise as P
#use result as R

(* ============================================================
   Public API
   ============================================================ *)

(* What the estimate came back as, each outcome its own. Linear (the digits,
   a text): one consumer takes it apart with case+ ~; one no consumer takes is
   freed by promise's dispose *)
#pub datavtype estimate_answer =
  | EstimateIs of ([n:pos] dblob(n), [n:pos] dblob(n))
      (* the usage and the quota in bytes, each as its decimal digits *)
  | EstimateRefused of $R.option([n:nat] dblob(n))
      (* the promise rejected: with what, as text (googleSay's form), none
         when JS could not write it down *)
  | EstimateThrown of $R.option([n:nat] dblob(n))
      (* the call threw: what, as text, none when JS could not write it down *)
  | EstimateAnswerOdd of $R.option([n:nat] dblob(n))
      (* an answer with no usage or quota that is a whole number, at least
         0: the answer as text, none when JS could not write it down *)
  | EstimateUnexpected of Int                        (* a code JS never gives *)

(* Whether there is navigator.storage.estimate: in browsers and in the
   app's WebView (Chromium) *)
#pub fun storage_estimate_available(): bool

(* The storage's estimate: navigator.storage.estimate(), each outcome its own *)
#pub fun storage_estimate_answer(): $P.promise(estimate_answer, $P.Chained)

(* ============================================================
   WASM implementation
   ============================================================ *)

#target wasm begin

$UNSAFE begin
%{
extern int bats_js_storage_estimate_available(void);
extern void bats_js_storage_estimate(int);
extern int bats_js_storage_estimate_text(int, int);
%}
extern fun _bats_js_storage_estimate_available
  (): int = "mac#bats_js_storage_estimate_available"
extern fun _bats_js_storage_estimate
  (resolver_id: int): void = "mac#bats_js_storage_estimate"
extern fun _bats_js_storage_estimate_text
  (resolver_id: int, slot: int): int = "mac#bats_js_storage_estimate_text"
end

(* What JS kept as text under the call's number in a slot (0 the answer, or
   what the call rejected with or threw; 1 the answer's usage; 2 its quota),
   none when it kept nothing there *)
fn _text (resolver_id: int, slot: int): $R.option([n:nat] dblob(n)) = let
  val handle = _bats_js_storage_estimate_text(resolver_id, slot)
in
  if handle <= 0 then $R.none()
  else blob_claim($UNSAFE begin $UNSAFE.cast{blob_handle}(handle) end)
end

fn _free_text (text: $R.option([n:nat] dblob(n))): void =
  case+ text of ~$R.some(blob) => blob_free(blob) | ~$R.none() => ()

(* Whether a[i, m) are all digits *)
fun _digits_from {l:agz}{m:pos}{i:nat | i <= m} .<m - i>.
  (a: !$A.arr(byte, l, m), i: int i, m: int m): [b:bool] bool b =
  if i < m then let
      val c = byte2int0($A.get<byte>(a, i))
    in
      if c < 48 then false
      else if c > 57 then false
      else _digits_from(a, i + 1, m)
    end
  else true

(* Whether a text is digits, as JSON writes a whole number that is at least 0
   and under 10^21 (a longer one it writes with an exponent, so a text of
   more than 32 bytes is no such number) *)
fn _is_digits {n:nat} (text: !dblob(n)): [b:bool | (~b) || n > 0] bool b = let
  val n = blob_len(text)
in
  if n <= 0 then false
  else if n > 32 then false
  else let
    val a = $A.alloc<byte>(n)
    val () = blob_read(text, 0, a, n)
    val digits = _digits_from(a, 0, n)
    val () = $A.free<byte>(a)
  in digits end
end

(* An answer: the estimate when its usage and quota are digits, else the
   answer as text *)
fn _answered (resolver_id: int): estimate_answer = let
  val answer = _text(resolver_id, 0)
  val usage = _text(resolver_id, 1)
  val quota = _text(resolver_id, 2)
in
  case+ usage of
  | ~$R.some(u) => (case+ quota of
    | ~$R.some(q) =>
      if _is_digits(u) then
        (if _is_digits(q) then let
            val () = _free_text(answer)
          in EstimateIs(u, q) end
        else let
            val () = blob_free(u)
            val () = blob_free(q)
          in EstimateAnswerOdd(answer) end)
      else let
          val () = blob_free(u)
          val () = blob_free(q)
        in EstimateAnswerOdd(answer) end
    | ~$R.none() => let val () = blob_free(u) in EstimateAnswerOdd(answer) end)
  | ~$R.none() => let val () = _free_text(quota) in EstimateAnswerOdd(answer) end
end

(* JS's codes: 1 answered (the answer, its usage and its quota kept), -1 the
   promise rejected and -2 the call threw (what, kept in slot 0); any other is
   a code JS never gives, and whatever JS kept with it is freed *)
fn _answer (code: Int, resolver_id: int): estimate_answer =
  if code = 1 then _answered(resolver_id)
  else if code = ~1 then EstimateRefused(_text(resolver_id, 0))
  else if code = ~2 then EstimateThrown(_text(resolver_id, 0))
  else let
    val () = _free_text(_text(resolver_id, 0))
    val () = _free_text(_text(resolver_id, 1))
    val () = _free_text(_text(resolver_id, 2))
  in EstimateUnexpected(code) end

(* An answer nobody took: its digits or text freed *)
implement $P.dispose<estimate_answer>(answer) =
  case+ answer of
  | ~EstimateIs(usage, quota) => let val () = blob_free(usage) in blob_free(quota) end
  | ~EstimateRefused(text) => _free_text(text)
  | ~EstimateThrown(text) => _free_text(text)
  | ~EstimateAnswerOdd(text) => _free_text(text)
  | ~EstimateUnexpected(_) => ()

implement storage_estimate_available() = _bats_js_storage_estimate_available() > 0

implement storage_estimate_answer() = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_storage_estimate(id)
in $P.and_then<Int><estimate_answer>(p, llam (code) =>
  $P.ret<estimate_answer>(_answer(code, id))) end

end (* #target wasm *)
