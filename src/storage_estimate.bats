(* storage_estimate -- the storage's estimate: navigator.storage.estimate()
   (bridge#343; keyword: storage-estimate)

   The bytes the origin uses and the most it may use, as the platform
   estimates them (StorageManager.estimate(): a promise of a StorageEstimate,
   whose usage and quota are numbers of bytes). JS writes down what came back
   and decides nothing: each value as text in googleKeep's form, and, in the
   code, the form of each text and the typeof of each value. Bats decodes it
   once, here: a usage and a quota whose typeof is number and whose JSON is
   digits (a whole number, at least 0) are the estimate, given as their
   digits, since bytes go past 2^31, with the answer (so a field the atom does
   not read, Chromium's usageDetails, is not dropped). Any other answer (with
   the answer, its usage and its quota as JS wrote them), a rejection, a throw
   of the call, a throw while the usage or the quota is read and a code JS
   never gives are each their own outcome, each with every value JS wrote
   down. What is done with the numbers (quire#1479's failure report) is the
   app's.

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

(* A value's typeof, as JS wrote it down: TypeOther for one of no name here *)
#pub datatype estimate_type =
  | TypeUndefined | TypeObject | TypeBoolean | TypeNumber | TypeBigint
  | TypeString | TypeSymbol | TypeFunction | TypeOther

(* A value's text, in the form JS wrote it (googleKeep's): its JSON; String of
   it when JSON gave no text; its typeof when String threw; no text for
   undefined; its typeof when its text could not be kept; nothing when that
   could not be kept either *)
#pub datavtype estimate_text =
  | TextJson of [n:nat] dblob(n)
  | TextString of [n:nat] dblob(n)
  | TextType of [n:nat] dblob(n)
  | TextUndefined
  | TextTypeKept of [n:nat] dblob(n)
  | TextNotKept

(* A value JS wrote down: its typeof and its text *)
#pub datavtype estimate_value = EstimateValue of (estimate_type, estimate_text)

(* What the estimate came back as, each outcome its own. Linear (the digits,
   the texts): one consumer takes it apart with case+ ~; one no consumer takes
   is freed by promise's dispose *)
#pub datavtype estimate_answer =
  | EstimateIs of ([n:pos] dblob(n), [n:pos] dblob(n), estimate_value)
      (* the usage and the quota in bytes, each as its decimal digits, and the
         answer *)
  | EstimateRefused of estimate_value
      (* the promise rejected: with what *)
  | EstimateThrown of estimate_value
      (* the call threw: what *)
  | EstimateAnswerOdd of (estimate_value, estimate_value, estimate_value)
      (* an answer whose usage or quota is not a number that JSON writes as
         digits: the answer, its usage and its quota *)
  | EstimateUsageThrown of (estimate_value, estimate_value)
      (* reading the answer's usage threw (an answer of nothing or null too,
         which has no field to read): the answer, and what threw *)
  | EstimateQuotaThrown of (estimate_value, estimate_value, estimate_value)
      (* reading the answer's quota threw: the answer, its usage, and what
         threw *)
  | EstimateUnexpected of (Int, $R.option([n:nat] dblob(n)), $R.option([n:nat] dblob(n)), $R.option([n:nat] dblob(n)))
      (* a code JS never gives, and the texts JS kept with it under the call's
         number, in slots 0, 1 and 2, as it kept them *)

(* A value let go: its text freed *)
#pub fn estimate_value_free (value: estimate_value): void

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
   what the call rejected with or threw; 1 the answer's usage, or what threw
   as it was read; 2 its quota, or what threw as it was read), none when it
   kept nothing there *)
fn _text (resolver_id: int, slot: int): $R.option([n:nat] dblob(n)) = let
  val handle = _bats_js_storage_estimate_text(resolver_id, slot)
in
  if handle <= 0 then $R.none()
  else blob_claim($UNSAFE begin $UNSAFE.cast{blob_handle}(handle) end)
end

fn _free_text (text: $R.option([n:nat] dblob(n))): void =
  case+ text of ~$R.some(blob) => blob_free(blob) | ~$R.none() => ()

(* The text of a value, as JS kept it, none when it kept none *)
fn _kept (value: estimate_value): $R.option([n:nat] dblob(n)) = let
  val ~EstimateValue(_, text) = value
in
  case+ text of
  | ~TextJson(blob) => $R.some(blob)
  | ~TextString(blob) => $R.some(blob)
  | ~TextType(blob) => $R.some(blob)
  | ~TextUndefined() => $R.none()
  | ~TextTypeKept(blob) => $R.some(blob)
  | ~TextNotKept() => $R.none()
end

implement estimate_value_free(value) = _free_text(_kept(value))

(* JS's number of a typeof (1 to 8; 9 one of no name here) *)
fn _type (kind: int): estimate_type =
  if kind = 1 then TypeUndefined()
  else if kind = 2 then TypeObject()
  else if kind = 3 then TypeBoolean()
  else if kind = 4 then TypeNumber()
  else if kind = 5 then TypeBigint()
  else if kind = 6 then TypeString()
  else if kind = 7 then TypeSymbol()
  else if kind = 8 then TypeFunction()
  else TypeOther()

(* A value from its two digits in the code (the form of its text, 1 to 6, and
   its typeof, 1 to 9) and the text JS kept: a form with a text (1, 2, 3, 5)
   comes with one, a form without (4, 6) with none; anything else is what JS
   never gives, kept as it came *)
fn _value (fact: int, text: $R.option([n:nat] dblob(n)))
  : $R.result(estimate_value, $R.option([n:nat] dblob(n))) = let
  val form = fact / 10
  val kind = fact - form * 10
in
  if form < 1 then $R.err(text)
  else if form > 6 then $R.err(text)
  else if kind < 1 then $R.err(text)
  else case+ text of
    | ~$R.some(blob) =>
      if form = 1 then $R.ok(EstimateValue(_type(kind), TextJson(blob)))
      else if form = 2 then $R.ok(EstimateValue(_type(kind), TextString(blob)))
      else if form = 3 then $R.ok(EstimateValue(_type(kind), TextType(blob)))
      else if form = 5 then $R.ok(EstimateValue(_type(kind), TextTypeKept(blob)))
      else $R.err($R.some(blob))
    | ~$R.none() =>
      if form = 4 then $R.ok(EstimateValue(_type(kind), TextUndefined()))
      else if form = 6 then $R.ok(EstimateValue(_type(kind), TextNotKept()))
      else $R.err($R.none())
end

(* A slot as JS kept it: its text, decoded or not *)
fn _raw (slot: $R.result(estimate_value, $R.option([n:nat] dblob(n)))): $R.option([n:nat] dblob(n)) =
  case+ slot of ~$R.ok(value) => _kept(value) | ~$R.err(text) => text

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

fn _is_number (kind: estimate_type): bool =
  case+ kind of
  | TypeUndefined() => false | TypeObject() => false | TypeBoolean() => false
  | TypeNumber() => true | TypeBigint() => false | TypeString() => false
  | TypeSymbol() => false | TypeFunction() => false | TypeOther() => false

(* A number of bytes: the digits of a value whose typeof is number and whose
   JSON is digits, else the value *)
datavtype bytes_read =
  | {n:pos} BytesAre of dblob(n)
  | BytesNot of estimate_value

fn _bytes (value: estimate_value): bytes_read = let
  val ~EstimateValue(kind, text) = value
in
  case+ text of
  | ~TextJson(blob) =>
    if _is_number(kind) then (if _is_digits(blob) then BytesAre(blob)
      else BytesNot(EstimateValue(kind, TextJson(blob))))
    else BytesNot(EstimateValue(kind, TextJson(blob)))
  | ~TextString(blob) => BytesNot(EstimateValue(kind, TextString(blob)))
  | ~TextType(blob) => BytesNot(EstimateValue(kind, TextType(blob)))
  | ~TextUndefined() => BytesNot(EstimateValue(kind, TextUndefined()))
  | ~TextTypeKept(blob) => BytesNot(EstimateValue(kind, TextTypeKept(blob)))
  | ~TextNotKept() => BytesNot(EstimateValue(kind, TextNotKept()))
end

(* An answer: the estimate when its usage and quota are numbers of bytes,
   else the answer odd, with its usage and quota *)
fn _answered (answer: estimate_value, usage: estimate_value, quota: estimate_value): estimate_answer =
  case+ _bytes(usage) of
  | ~BytesAre(used) => (case+ _bytes(quota) of
    | ~BytesAre(most) => EstimateIs(used, most, answer)
    | ~BytesNot(most) => EstimateAnswerOdd(answer, EstimateValue(TypeNumber(), TextJson(used)), most))
  | ~BytesNot(used) => EstimateAnswerOdd(answer, used, quota)

(* A code JS never gives, with the texts JS kept under the call's number *)
fn _unexpected (code: Int, resolver_id: int): estimate_answer = let
  val kept = _text(resolver_id, 0)
  val usage = _text(resolver_id, 1)
  val quota = _text(resolver_id, 2)
in EstimateUnexpected(code, kept, usage, quota) end

(* The three slots of an answer (1) or of a throw while the quota was read (5) *)
fn _three (code: Int, step: int, resolver_id: int, first: int, second: int, third: int): estimate_answer = let
  val slot0 = _value(first, _text(resolver_id, 0))
  val slot1 = _value(second, _text(resolver_id, 1))
  val slot2 = _value(third, _text(resolver_id, 2))
in
  case+ slot0 of
  | ~$R.ok(v0) => (case+ slot1 of
    | ~$R.ok(v1) => (case+ slot2 of
      | ~$R.ok(v2) => if step = 1 then _answered(v0, v1, v2) else EstimateQuotaThrown(v0, v1, v2)
      | ~$R.err(t2) => EstimateUnexpected(code, _kept(v0), _kept(v1), t2))
    | ~$R.err(t1) => EstimateUnexpected(code, _kept(v0), t1, _raw(slot2)))
  | ~$R.err(t0) => EstimateUnexpected(code, t0, _raw(slot1), _raw(slot2))
end

(* JS's code: where the call was (1 answered, 2 the promise rejected, 3 the
   call threw, 4 reading the usage threw, 5 reading the quota threw), then two
   digits for each slot JS wrote (the form of its text and the number of its
   typeof), 0 for one it did not; any other code is one JS never gives, with
   whatever JS kept *)
fn _answer (code: Int, resolver_id: int): estimate_answer =
  if code <= 0 then _unexpected(code, resolver_id)
  else if code >= 10000000 then _unexpected(code, resolver_id)
  else let
    val step = code - (code / 10) * 10
    val first = code / 10 - (code / 1000) * 100
    val second = code / 1000 - (code / 100000) * 100
    val third = code / 100000
  in
    if step = 1 then _three(code, step, resolver_id, first, second, third)
    else if step = 5 then _three(code, step, resolver_id, first, second, third)
    else if step = 4 then (if third <> 0 then _unexpected(code, resolver_id)
      else let
        val slot0 = _value(first, _text(resolver_id, 0))
        val slot1 = _value(second, _text(resolver_id, 1))
      in
        case+ slot0 of
        | ~$R.ok(v0) => (case+ slot1 of
          | ~$R.ok(v1) => EstimateUsageThrown(v0, v1)
          | ~$R.err(t1) => EstimateUnexpected(code, _kept(v0), t1, _text(resolver_id, 2)))
        | ~$R.err(t0) => EstimateUnexpected(code, t0, _raw(slot1), _text(resolver_id, 2))
      end)
    else if step < 2 then _unexpected(code, resolver_id)
    else if step > 3 then _unexpected(code, resolver_id)
    else if second <> 0 then _unexpected(code, resolver_id)
    else if third <> 0 then _unexpected(code, resolver_id)
    else case+ _value(first, _text(resolver_id, 0)) of
      | ~$R.ok(v0) => if step = 2 then EstimateRefused(v0) else EstimateThrown(v0)
      | ~$R.err(t0) => EstimateUnexpected(code, t0, _text(resolver_id, 1), _text(resolver_id, 2))
  end

(* An answer nobody took: its digits and texts freed *)
implement $P.dispose<estimate_answer>(answer) =
  case+ answer of
  | ~EstimateIs(usage, quota, text) => let
      val () = blob_free(usage)
      val () = blob_free(quota)
    in estimate_value_free(text) end
  | ~EstimateRefused(what) => estimate_value_free(what)
  | ~EstimateThrown(what) => estimate_value_free(what)
  | ~EstimateAnswerOdd(text, usage, quota) => let
      val () = estimate_value_free(text)
      val () = estimate_value_free(usage)
    in estimate_value_free(quota) end
  | ~EstimateUsageThrown(text, what) => let
      val () = estimate_value_free(text)
    in estimate_value_free(what) end
  | ~EstimateQuotaThrown(text, usage, what) => let
      val () = estimate_value_free(text)
      val () = estimate_value_free(usage)
    in estimate_value_free(what) end
  | ~EstimateUnexpected(_, kept, usage, quota) => let
      val () = _free_text(kept)
      val () = _free_text(usage)
    in _free_text(quota) end

implement storage_estimate_available() = _bats_js_storage_estimate_available() > 0

implement storage_estimate_answer() = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_storage_estimate(id)
in $P.and_then<Int><estimate_answer>(p, llam (code) =>
  $P.ret<estimate_answer>(_answer(code, id))) end

end (* #target wasm *)
