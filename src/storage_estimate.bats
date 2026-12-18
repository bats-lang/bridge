(* storage_estimate -- the storage's estimate: navigator.storage.estimate()
   (bridge#343; keyword: storage-estimate)

   The bytes the origin uses and the most it may use, as the platform
   estimates them (StorageManager.estimate(): a promise of a StorageEstimate,
   whose usage and quota are numbers of bytes). JS writes down what came back
   and decides nothing: each value as text in googleKeep's form, and, in the
   code, where the call was, the form of each text and the typeof of each
   value. Bats decodes it once, here (a text over 1 MiB kept as its length
   and its first 1 MiB): a usage and a quota whose typeof is number and whose JSON is
   digits (a whole number, at least 0) are the estimate, given as their
   digits, since bytes go past 2^31, with the answer (so a field the atom does
   not read, Chromium's usageDetails, is not dropped). Any other answer (with
   the answer, its usage and its quota as JS wrote them), a rejection, a throw
   of the lookup of estimate, a throw of the call, a call that gives no
   promise, a throw while the usage or the quota is read and a code JS never
   gives are each their own outcome, each with every value JS wrote down; so
   is a presence check whose lookup throws. What is done with the numbers (quire#1479's failure report) is the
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

(* The form JS wrote a text in (googleKeep's): its JSON; String of it when JSON
   gave no text; its typeof when String threw; its typeof when its text could
   not be kept *)
#pub datatype estimate_form = FormJson | FormString | FormType | FormTypeKept

(* A value's text: whole when it is at most 1 MiB, else its length and its
   first 1 MiB; no text for undefined; nothing when not even its typeof could
   be kept *)
#pub datavtype estimate_text =
  | TextWhole of (estimate_form, [n:nat | n <= 1048576] dblob(n))
  | TextCut of (estimate_form, [t:int | t > 1048576] int t, [l:agz] $A.arr(byte, l, 1048576))
  | TextUndefined
  | TextNotKept

(* A value JS wrote down: its typeof and its text *)
#pub datavtype estimate_value = EstimateValue of (estimate_type, estimate_text)

(* A text JS kept with a code it never gives, in no form known: whole when it
   is at most 1 MiB, else its length and its first 1 MiB *)
#pub datavtype estimate_raw =
  | RawWhole of [n:nat | n <= 1048576] dblob(n)
  | RawCut of ([t:int | t > 1048576] int t, [l:agz] $A.arr(byte, l, 1048576))

(* What the estimate came back as, each outcome its own. Linear (the digits,
   the texts): one consumer takes it apart with case+ ~; one no consumer takes
   is freed by promise's dispose *)
#pub datavtype estimate_answer =
  | EstimateIs of ([n:pos] dblob(n), [n:pos] dblob(n), estimate_value)
      (* the usage and the quota in bytes, each as its decimal digits, and the
         answer *)
  | EstimateRefused of estimate_value
      (* the promise rejected: with what *)
  | EstimateLookupThrown of estimate_value
      (* looking navigator.storage.estimate up threw: what *)
  | EstimateThrown of estimate_value
      (* the call threw: what *)
  | EstimateNoPromise of estimate_value
      (* the call gave something that is not a promise: what *)
  | EstimateAnswerOdd of (estimate_value, estimate_value, estimate_value)
      (* an answer whose usage or quota is not a number that JSON writes as
         digits: the answer, its usage and its quota *)
  | EstimateUsageThrown of (estimate_value, estimate_value)
      (* reading the answer's usage threw (an answer of nothing or null too,
         which has no field to read): the answer, and what threw *)
  | EstimateQuotaThrown of (estimate_value, estimate_value, estimate_value)
      (* reading the answer's quota threw: the answer, its usage, and what
         threw *)
  | EstimateUnexpected of (Int, $R.option(estimate_raw), $R.option(estimate_raw), $R.option(estimate_raw))
      (* a code JS never gives, and the texts JS kept with it under the call's
         number, in slots 0, 1 and 2, as it kept them *)

(* Whether there is navigator.storage.estimate, each answer its own *)
#pub datavtype estimate_presence =
  | EstimateAvailable
  | EstimateNotAvailable
  | EstimatePresenceThrown of estimate_value
      (* looking navigator.storage or its estimate up threw: what *)
  | EstimatePresenceUnexpected of (Int, $R.option(estimate_raw))
      (* a code JS never gives, and the text JS kept with it *)

(* A value let go: its text freed *)
#pub fn estimate_value_free (value: estimate_value): void

(* A text kept with a code JS never gives, let go *)
#pub fn estimate_raw_free (raw: estimate_raw): void

(* What JS kept under a call's number in a slot (0 to 2), decoded from the
   two digits estimateKeep gave for it: the value, or the text as JS kept it
   when the digits are ones JS never gives. For another atom whose JS writes
   its answer down with estimateKeep (package_info.bats, bridge#344) *)
#pub fn estimate_value_kept (resolver_id: int, slot: int, fact: int)
  : $R.result(estimate_value, $R.option(estimate_raw))

(* The text JS kept under a call's number in a slot, as it kept it: for a code
   JS never gives *)
#pub fn estimate_raw_kept (resolver_id: int, slot: int): $R.option(estimate_raw)

(* Whether there is navigator.storage.estimate: in browsers and in the app's
   WebView (Chromium) *)
#pub fun storage_estimate_available(): estimate_presence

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
  (): [v:int] int v = "mac#bats_js_storage_estimate_available"
extern fun _bats_js_storage_estimate
  (resolver_id: int): void = "mac#bats_js_storage_estimate"
extern fun _bats_js_storage_estimate_text
  (resolver_id: int, slot: int): int = "mac#bats_js_storage_estimate_text"
end

(* What JS kept as text under the call's number in a slot (0 the answer, or
   what the call rejected with, threw or gave; 1 the answer's usage, or what
   threw as it was read; 2 its quota, or what threw as it was read), none when
   it kept nothing there. The presence check keeps its text under the number
   -1 *)
fn _text (resolver_id: int, slot: int): $R.option([n:nat] dblob(n)) = let
  val handle = _bats_js_storage_estimate_text(resolver_id, slot)
in
  if handle <= 0 then $R.none()
  else blob_claim($UNSAFE begin $UNSAFE.cast{blob_handle}(handle) end)
end

(* A text over 1 MiB: its first 1 MiB, the blob freed *)
fn _cut {n:nat | n > 1048576} (blob: dblob(n)): [l:agz] $A.arr(byte, l, 1048576) = let
  val bytes = $A.alloc<byte>(1048576)
  val () = blob_read(blob, 0, bytes, 1048576)
  val () = blob_free(blob)
in bytes end

(* A kept text as a raw one, cut over 1 MiB *)
fn _raw_of (text: $R.option([n:nat] dblob(n))): $R.option(estimate_raw) =
  case+ text of
  | ~$R.none() => $R.none()
  | ~$R.some(blob) => let
      val n = blob_len(blob)
    in
      if n <= 1048576 then $R.some(RawWhole(blob))
      else $R.some(RawCut(n, _cut(blob)))
    end

(* A text in its form, cut over 1 MiB *)
fn _text_of {n:nat} (form: estimate_form, blob: dblob(n)): estimate_text = let
  val n = blob_len(blob)
in
  if n <= 1048576 then TextWhole(form, blob)
  else TextCut(form, n, _cut(blob))
end

implement estimate_raw_free(raw) =
  case+ raw of
  | ~RawWhole(blob) => blob_free(blob)
  | ~RawCut(_, bytes) => $A.free<byte>(bytes)

fn _raw_free (raw: $R.option(estimate_raw)): void =
  case+ raw of ~$R.some(text) => estimate_raw_free(text) | ~$R.none() => ()

(* The text of a value, as JS kept it, none when it kept none *)
fn _kept (value: estimate_value): $R.option(estimate_raw) = let
  val ~EstimateValue(_, text) = value
in
  case+ text of
  | ~TextWhole(_, blob) => $R.some(RawWhole(blob))
  | ~TextCut(_, n, bytes) => $R.some(RawCut(n, bytes))
  | ~TextUndefined() => $R.none()
  | ~TextNotKept() => $R.none()
end

implement estimate_value_free(value) = _raw_free(_kept(value))

(* JS's number of a typeof other than undefined (2 to 8; 9 one of no name
   here); undefined is the shape of its own below *)
fn _type (kind: int): estimate_type =
  if kind = 2 then TypeObject()
  else if kind = 3 then TypeBoolean()
  else if kind = 4 then TypeNumber()
  else if kind = 5 then TypeBigint()
  else if kind = 6 then TypeString()
  else if kind = 7 then TypeSymbol()
  else if kind = 8 then TypeFunction()
  else TypeOther()

(* What a value's two digits in the code say (the form of its text and the
   number of its typeof), matched positively: a text in form 1 JSON, 2
   String, 3 typeof or 5 typeof kept with a typeof 2 to 9; undefined (41,
   googleSay's form 4, which comes exactly with typeof 1); nothing kept (form
   6) with a typeof 2 to 9; anything else is what JS never gives. The typeof
   undefined with another form is an [[IsHTMLDDA]] value such as
   document.all, which only a replaced estimate can give: it is one of those *)
datavtype fact_shape =
  | ShapeText of (estimate_form, estimate_type)
  | ShapeUndefined
  | ShapeNotKept of estimate_type
  | ShapeUnknown

fn _shape (fact: int): fact_shape = let
  val form = fact / 10
  val kind = fact - form * 10
in
  if fact = 41 then ShapeUndefined()
  else if kind < 2 then ShapeUnknown()
  else if form = 1 then ShapeText(FormJson(), _type(kind))
  else if form = 2 then ShapeText(FormString(), _type(kind))
  else if form = 3 then ShapeText(FormType(), _type(kind))
  else if form = 5 then ShapeText(FormTypeKept(), _type(kind))
  else if form = 6 then ShapeNotKept(_type(kind))
  else ShapeUnknown()
end

(* A value from its two digits and the text JS kept: a shape with a text
   comes with one, a shape without with none; anything else is kept as it
   came, unexpected *)
fn _value (fact: int, text: $R.option([n:nat] dblob(n)))
  : $R.result(estimate_value, $R.option(estimate_raw)) =
  case+ _shape(fact) of
  | ~ShapeText(form, kind) => (case+ text of
    | ~$R.some(blob) => $R.ok(EstimateValue(kind, _text_of(form, blob)))
    | ~$R.none() => $R.err($R.none()))
  | ~ShapeUndefined() => (case+ text of
    | ~$R.none() => $R.ok(EstimateValue(TypeUndefined(), TextUndefined()))
    | ~$R.some(blob) => $R.err(_raw_of($R.some(blob))))
  | ~ShapeNotKept(kind) => (case+ text of
    | ~$R.none() => $R.ok(EstimateValue(kind, TextNotKept()))
    | ~$R.some(blob) => $R.err(_raw_of($R.some(blob))))
  | ~ShapeUnknown() => $R.err(_raw_of(text))

implement estimate_value_kept (resolver_id, slot, fact) = _value(fact, _text(resolver_id, slot))

implement estimate_raw_kept (resolver_id, slot) = _raw_of(_text(resolver_id, slot))

(* A slot as JS kept it: its text, decoded or not *)
fn _raw (slot: $R.result(estimate_value, $R.option(estimate_raw))): $R.option(estimate_raw) =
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

fn _is_json (form: estimate_form): bool =
  case+ form of
  | FormJson() => true | FormString() => false | FormType() => false | FormTypeKept() => false

(* A number of bytes: the digits of a value whose typeof is number and whose
   text is its JSON, all digits; else the value *)
datavtype bytes_read =
  | {n:pos | n <= 1048576} BytesAre of dblob(n)
  | BytesNot of estimate_value

fn _bytes (value: estimate_value): bytes_read = let
  val ~EstimateValue(kind, text) = value
in
  case+ text of
  | ~TextWhole(form, blob) =>
    if _is_number(kind) then (if _is_json(form) then (if _is_digits(blob) then BytesAre(blob)
        else BytesNot(EstimateValue(kind, TextWhole(form, blob))))
      else BytesNot(EstimateValue(kind, TextWhole(form, blob))))
    else BytesNot(EstimateValue(kind, TextWhole(form, blob)))
  | ~TextCut(form, n, bytes) => BytesNot(EstimateValue(kind, TextCut(form, n, bytes)))
  | ~TextUndefined() => BytesNot(EstimateValue(kind, TextUndefined()))
  | ~TextNotKept() => BytesNot(EstimateValue(kind, TextNotKept()))
end

(* An answer: the estimate when its usage and quota are numbers of bytes,
   else the answer odd, with its usage and quota *)
fn _answered (answer: estimate_value, usage: estimate_value, quota: estimate_value): estimate_answer =
  case+ _bytes(usage) of
  | ~BytesAre(used) => (case+ _bytes(quota) of
    | ~BytesAre(most) => EstimateIs(used, most, answer)
    | ~BytesNot(most) => EstimateAnswerOdd(answer, EstimateValue(TypeNumber(), TextWhole(FormJson(), used)), most))
  | ~BytesNot(used) => EstimateAnswerOdd(answer, used, quota)

(* A code JS never gives, with the texts JS kept under the call's number *)
fn _unexpected (code: Int, resolver_id: int): estimate_answer = let
  val kept = _raw_of(_text(resolver_id, 0))
  val usage = _raw_of(_text(resolver_id, 1))
  val quota = _raw_of(_text(resolver_id, 2))
in EstimateUnexpected(code, kept, usage, quota) end

(* The three slots of an answer (1) or of a throw while the quota was read (7) *)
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

(* The one slot of a rejection (2), a throw of the lookup (3) or of the call
   (4), or what the call gave that is no promise (5) *)
fn _one (code: Int, step: int, resolver_id: int, first: int): estimate_answer =
  case+ _value(first, _text(resolver_id, 0)) of
  | ~$R.ok(v0) =>
    if step = 2 then EstimateRefused(v0)
    else if step = 3 then EstimateLookupThrown(v0)
    else if step = 4 then EstimateThrown(v0)
    else EstimateNoPromise(v0)
  | ~$R.err(t0) => let
      val usage = _raw_of(_text(resolver_id, 1))
    in EstimateUnexpected(code, t0, usage, _raw_of(_text(resolver_id, 2))) end

(* JS's code: where the call was (1 answered, 2 the promise rejected, 3 the
   lookup of estimate threw, 4 the call threw, 5 the call gave no promise, 6
   reading the usage threw, 7 reading the quota threw), then two digits for
   each slot JS wrote (the form of its text and the number of its typeof), 0
   for one it did not. Matched positively: a step with the slots it writes
   and no other; any other code is one JS never gives, with whatever JS kept
   (a code that is not positive has a last digit of 0 or less, and one of
   eight digits or more a slot 2 past form 6, so both are of those) *)
datatype step_shape = StepThree | StepUsage | StepOne | StepUnknown

fn _step_shape (step: int, second: int, third: int): step_shape =
  if step = 1 then StepThree()
  else if step = 7 then StepThree()
  else if step = 6 && third = 0 then StepUsage()
  else if second <> 0 then StepUnknown()
  else if third <> 0 then StepUnknown()
  else if step = 2 then StepOne()
  else if step = 3 then StepOne()
  else if step = 4 then StepOne()
  else if step = 5 then StepOne()
  else StepUnknown()

fn _answer (code: Int, resolver_id: int): estimate_answer = let
  val step = code - (code / 10) * 10
  val first = code / 10 - (code / 1000) * 100
  val second = code / 1000 - (code / 100000) * 100
  val third = code / 100000
in
  case+ _step_shape(step, second, third) of
  | StepThree() => _three(code, step, resolver_id, first, second, third)
  | StepUsage() => let
        val slot0 = _value(first, _text(resolver_id, 0))
        val slot1 = _value(second, _text(resolver_id, 1))
      in
        case+ slot0 of
        | ~$R.ok(v0) => (case+ slot1 of
          | ~$R.ok(v1) => EstimateUsageThrown(v0, v1)
          | ~$R.err(t1) => EstimateUnexpected(code, _kept(v0), t1, _raw_of(_text(resolver_id, 2))))
        | ~$R.err(t0) => EstimateUnexpected(code, t0, _raw(slot1), _raw_of(_text(resolver_id, 2)))
      end
  | StepOne() => _one(code, step, resolver_id, first)
  | StepUnknown() => _unexpected(code, resolver_id)
end

(* An answer nobody took: its digits and texts freed *)
implement $P.dispose<estimate_answer>(answer) =
  case+ answer of
  | ~EstimateIs(usage, quota, text) => let
      val () = blob_free(usage)
      val () = blob_free(quota)
    in estimate_value_free(text) end
  | ~EstimateRefused(what) => estimate_value_free(what)
  | ~EstimateLookupThrown(what) => estimate_value_free(what)
  | ~EstimateThrown(what) => estimate_value_free(what)
  | ~EstimateNoPromise(what) => estimate_value_free(what)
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
      val () = _raw_free(kept)
      val () = _raw_free(usage)
    in _raw_free(quota) end

(* JS's presence code: 1 there, 2 not there, 3 the lookup threw, plus 10
   times the two digits of what threw (its text kept under the number -1);
   any other is one JS never gives *)
implement storage_estimate_available() = let
  val code = _bats_js_storage_estimate_available()
in
  if code = 1 then EstimateAvailable()
  else if code = 2 then EstimateNotAvailable()
  else if code - (code / 10) * 10 = 3 then (case+ _value(code / 10, _text(~1, 0)) of
    | ~$R.ok(what) => EstimatePresenceThrown(what)
    | ~$R.err(text) => EstimatePresenceUnexpected(code, text))
  else EstimatePresenceUnexpected(code, _raw_of(_text(~1, 0)))
end

implement storage_estimate_answer() = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_storage_estimate(id)
in $P.and_then<Int><estimate_answer>(p, llam (code) =>
  $P.ret<estimate_answer>(_answer(code, id))) end

end (* #target wasm *)
