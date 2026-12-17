(* package_info -- the app's own package and the WebView's package, as
   Android's package manager reports them (bridge#344, for quire#1479;
   keyword: package-info)

   Two atoms on bats-lang/capacitor-plugins' package-info plugin
   (PluginPackageInfo in plugins.bats, the one file that names a plugin):
   app_package_answer is its getAppPackage (PackageManager.getPackageInfo of
   the app's own package: the name, the version name, the first install and
   last update times, the SHA-256 of each signing certificate) and
   webview_package_answer its getWebViewPackage
   (WebViewCompat.getCurrentWebViewPackage: the name, the version name and
   the last update time, or none), each with its _available. The plugin is
   Android's only: in a browser there is no plugin to call, and on a
   platform with none of its own the call rejects with UNIMPLEMENTED.

   JS writes down what came back and decides nothing, with the storage
   estimate's estimateKeep (storage_estimate.bats: googleKeep's form, the
   typeof as a fact), so a value here is an estimate_value. Bats decodes it
   once, here, with the json package: each outcome the plugin documents
   (the package, no WebView package, a rejection with a code the method
   documents and its message, UNIMPLEMENTED, no plugin) is a constructor of
   its own; an answer the types rule out (a field missing, of another JSON
   kind, empty, a time that is not digits, a certificate that is not 64
   lowercase hex digits, a code the method does not document) is
   ...Unexpected naming the field and the flaw, with the answer as JS wrote
   it; so are a throw of the plugin's lookup, of the method's lookup and of
   the call, a call that gives no promise and a code JS never gives. A
   time is the platform's milliseconds since 1970 as decimal digits, kept as
   digits (they go past 2^31). What is done with them (quire#1479's failure
   report) is the app's.

   A module of its own because it adds imports to the wasm module (the
   bridge forms produce_bridge_package_info and
   produce_bridge_app_package_info carry them, the storage estimate's
   section too): a dependent that stages a module with a bridge form made
   before it must still instantiate (the overlap rule of
   repository-prototype's CLAUDE.md). *)

#include "share/atspre_staload.hats"
staload "./storage_estimate.bats"
staload "./decompress.bats"

#use array as A
#use json as J
#use promise as P
#use result as R

(* ============================================================
   Public API
   ============================================================ *)

(* Bytes of a JSON string the answer gave, not empty: the first n of the
   array *)
#pub datavtype package_bytes = {l:agz}{c:pos}{n:pos | n <= c} PackageBytes of ($A.arr(byte, l, c), int n)

(* A version name: none (null: the manifest names none), empty, or its
   bytes *)
#pub datavtype package_version =
  | PackageVersionNone
  | PackageVersionEmpty
  | PackageVersionText of package_bytes

(* A rejection's message: empty, or its bytes *)
#pub datavtype package_message =
  | PackageMessageEmpty
  | PackageMessageText of package_bytes

(* The SHA-256 of each signing certificate, each 64 lowercase hex digits, in
   the platform's order: at least one *)
#pub datavtype package_digests(int) =
  | PackageDigestLast(1) of package_bytes
  | {k:pos} PackageDigestMore(k + 1) of (package_bytes, package_digests(k))

(* The codes getAppPackage documents for a rejection *)
#pub datatype app_package_code = AppNameNotFound | AppUnexpected | AppInvalidOptions

(* The codes getWebViewPackage documents for a rejection *)
#pub datatype webview_package_code = WebViewUnexpected | WebViewInvalidOptions

(* Which text the plugin gave: the answer or a rejection *)
#pub datatype package_said = SaidAnswer | SaidRejection

(* A field of an answer or of a rejection *)
#pub datatype package_field =
  | FieldPackageName | FieldVersionName | FieldFirstInstallTime | FieldLastUpdateTime
  | FieldSigningCertificates | FieldWebViewPackage | FieldCode | FieldMessage

(* What is wrong with a field: missing; not a string (or, for a version
   name, neither a string nor null); empty; a time that is not decimal
   digits; certificates that are not a list, or an empty one, or one with
   an entry that is not 64 lowercase hex digits; a WebView package that is
   neither an object nor null; a code no method documents; a code another
   method documents (NAME_NOT_FOUND from getWebViewPackage) *)
#pub datatype package_flaw =
  | FlawMissing | FlawNotString | FlawEmpty | FlawNotDigits | FlawNotList
  | FlawNoCertificate | FlawNotDigest | FlawNotObject | FlawCodeUnknown | FlawCodeNotThisMethod

(* Where the call threw: looking the plugin up, looking its method up, or
   the call *)
#pub datatype package_throw = PluginLookupThrew | MethodLookupThrew | CallThrew

(* What the atoms do not recognise, each with what JS wrote down *)
#pub datavtype package_unexpected =
  | PackageNotJson of (package_said, estimate_value)
      (* a text not written as JSON, or over 1 MiB, or none *)
  | PackageUnparsed of (package_said, $J.parse_error, estimate_value)
      (* a JSON text the json package does not parse *)
  | PackageNotObject of (package_said, estimate_value)
      (* JSON of another kind than an object *)
  | PackageFieldOdd of (package_said, package_field, package_flaw, estimate_value)
      (* a field the types rule out *)
  | PackageThrown of (package_throw, estimate_value)
      (* what threw *)
  | PackageNoPromise of estimate_value
      (* the call gave something that is not a promise *)
  | PackageCodeOdd of (Int, $R.option(estimate_raw))
      (* a code JS never gives, and the text JS kept with it *)

(* The app's own package, each outcome its own *)
#pub datavtype app_package_outcome =
  | AppPackageIs of (package_bytes, package_version, package_bytes, package_bytes, [k:pos] package_digests(k), estimate_value)
      (* the package name, the version name, the first install time and the
         last update time (milliseconds since 1970, decimal digits), the
         signing certificates' SHA-256, and the answer *)
  | AppPackageRefused of (app_package_code, package_message, estimate_value)
      (* the plugin rejected with a code getAppPackage documents: the code,
         the message and the rejection *)
  | AppPackageUnimplemented of $R.option(estimate_value)
      (* no plugin (a browser), or a rejection with UNIMPLEMENTED: the
         rejection *)
  | AppPackageUnexpected of package_unexpected

(* The WebView's package, each outcome its own *)
#pub datavtype webview_package_outcome =
  | WebViewPackageIs of (package_bytes, package_version, package_bytes, estimate_value)
      (* the package name, the version name, the last update time
         (milliseconds since 1970, decimal digits), and the answer *)
  | WebViewPackageNone of estimate_value
      (* the platform reports no WebView package: the answer *)
  | WebViewPackageRefused of (webview_package_code, package_message, estimate_value)
  | WebViewPackageUnimplemented of $R.option(estimate_value)
  | WebViewPackageUnexpected of package_unexpected

(* Whether there is the plugin, each answer its own *)
#pub datavtype package_presence =
  | PackageAvailable
  | PackageNotAvailable
  | PackagePresenceThrown of estimate_value
      (* looking the plugin up threw: what *)
  | PackagePresenceUnexpected of (Int, $R.option(estimate_raw))
      (* a code JS never gives, and the text JS kept with it *)

#pub fn package_bytes_free (bytes: package_bytes): void

#pub fn package_version_free (version: package_version): void

#pub fn package_message_free (message: package_message): void

#pub fun package_digests_free {k:nat} (digests: package_digests(k)): void

#pub fn package_unexpected_free (unexpected: package_unexpected): void

(* Whether there is the package-info plugin for app_package_answer: in the
   Android app *)
#pub fun app_package_available(): package_presence

(* Whether there is the package-info plugin for webview_package_answer *)
#pub fun webview_package_available(): package_presence

(* The app's own package: the plugin's getAppPackage, each outcome its own *)
#pub fun app_package_answer(): $P.promise(app_package_outcome, $P.Chained)

(* The WebView's package: the plugin's getWebViewPackage, each outcome its
   own *)
#pub fun webview_package_answer(): $P.promise(webview_package_outcome, $P.Chained)

(* ============================================================
   WASM implementation
   ============================================================ *)

#target wasm begin

$UNSAFE begin
%{
extern int bats_js_package_info_available(void);
extern void bats_js_package_info(int, int);
%}
extern fun _bats_js_package_info_available
  (): [v:int] int v = "mac#bats_js_package_info_available"
extern fun _bats_js_package_info
  (resolver_id: int, method: int): void = "mac#bats_js_package_info"
end

implement package_bytes_free (bytes) = let
  val ~PackageBytes(array, _) = bytes
in $A.free<byte>(array) end

implement package_version_free (version) =
  case+ version of
  | ~PackageVersionNone() => ()
  | ~PackageVersionEmpty() => ()
  | ~PackageVersionText(text) => package_bytes_free(text)

implement package_message_free (message) =
  case+ message of
  | ~PackageMessageEmpty() => ()
  | ~PackageMessageText(text) => package_bytes_free(text)

fun _digests_free {k:nat} .<k>. (digests: package_digests(k)): void =
  case+ digests of
  | ~PackageDigestLast(last) => package_bytes_free(last)
  | ~PackageDigestMore(first, rest) => let
      val () = package_bytes_free(first)
    in _digests_free(rest) end

implement package_digests_free (digests) = _digests_free(digests)

implement package_unexpected_free (unexpected) =
  case+ unexpected of
  | ~PackageNotJson(_, what) => estimate_value_free(what)
  | ~PackageUnparsed(_, error, what) => let
      val _ = $J.parse_error_pos(error)
    in estimate_value_free(what) end
  | ~PackageNotObject(_, what) => estimate_value_free(what)
  | ~PackageFieldOdd(_, _, _, what) => estimate_value_free(what)
  | ~PackageThrown(_, what) => estimate_value_free(what)
  | ~PackageNoPromise(what) => estimate_value_free(what)
  | ~PackageCodeOdd(_, text) => (case+ text of
    | ~$R.some(raw) => estimate_raw_free(raw)
    | ~$R.none() => ())

(* Whether the first n bytes are those of key *)
fun _key_from {l:agz}{c:pos}{k:nat}{n:nat | n <= c; n == k}{i:nat | i <= n} .<n - i>.
  (name: !$A.arr(byte, l, c), key: string k, n: int n, i: int i): bool =
  if i >= n then true
  else if byte2int0($A.get<byte>(name, i)) <> char2int0(string_get_at(key, i)) then false
  else _key_from(name, key, n, i + 1)

fn _key_is {l:agz}{c:pos}{n:nat | n <= c}{k:nat}
  (name: !$A.arr(byte, l, c), n: int n, key: string k): bool = let
  val k = g1u2i(string1_length(key))
in if n = k then _key_from(name, key, n, 0) else false end

(* The keys a text is read for: of the app's answer, of the WebView answer,
   of its package, of a rejection *)
datatype key_set = KeysApp | KeysWebView | KeysWebViewPackage | KeysRejection

(* The slot of a key in its set, -1 for a key of no slot *)
fn _slot_of {l:agz}{c:pos}{n:nat | n <= c}
  (set: key_set, name: !$A.arr(byte, l, c), n: int n): int =
  case+ set of
  | KeysApp() =>
    if _key_is(name, n, "packageName") then 0
    else if _key_is(name, n, "versionName") then 1
    else if _key_is(name, n, "firstInstallTime") then 2
    else if _key_is(name, n, "lastUpdateTime") then 3
    else if _key_is(name, n, "signingCertificatesSha256") then 4
    else ~1
  | KeysWebView() => if _key_is(name, n, "webViewPackage") then 0 else ~1
  | KeysWebViewPackage() =>
    if _key_is(name, n, "packageName") then 0
    else if _key_is(name, n, "versionName") then 1
    else if _key_is(name, n, "lastUpdateTime") then 3
    else ~1
  | KeysRejection() =>
    if _key_is(name, n, "code") then 0
    else if _key_is(name, n, "message") then 1
    else ~1

(* The first value of each key of a set, by its slot *)
datavtype slots = Slots of ($R.option($J.json_v), $R.option($J.json_v), $R.option($J.json_v),
  $R.option($J.json_v), $R.option($J.json_v))

(* A slot with a value: the first one it was given *)
fn _keep (slot: $R.option($J.json_v), value: $J.json_v): $R.option($J.json_v) =
  case+ slot of
  | ~$R.none() => $R.some(value)
  | ~$R.some(first) => let val () = $J.json_free(value) in $R.some(first) end

fun _collect {sz:nat} .<sz>.
  (entries: $J.json_entries(sz), set: key_set, s0: $R.option($J.json_v), s1: $R.option($J.json_v),
   s2: $R.option($J.json_v), s3: $R.option($J.json_v), s4: $R.option($J.json_v)): slots =
  case+ entries of
  | ~$J.json_entries_nil() => Slots(s0, s1, s2, s3, s4)
  | ~$J.json_entries_cons(name, n, value, rest) => let
      val slot = _slot_of(set, name, n)
      val () = $A.free<byte>(name)
    in
      if slot = 0 then _collect(rest, set, _keep(s0, value), s1, s2, s3, s4)
      else if slot = 1 then _collect(rest, set, s0, _keep(s1, value), s2, s3, s4)
      else if slot = 2 then _collect(rest, set, s0, s1, _keep(s2, value), s3, s4)
      else if slot = 3 then _collect(rest, set, s0, s1, s2, _keep(s3, value), s4)
      else if slot = 4 then _collect(rest, set, s0, s1, s2, s3, _keep(s4, value))
      else let val () = $J.json_free(value) in _collect(rest, set, s0, s1, s2, s3, s4) end
    end

fn _slots (entries: $J.json_entries_v, set: key_set): slots =
  _collect(entries, set, $R.none(), $R.none(), $R.none(), $R.none(), $R.none())

fn _drop (slot: $R.option($J.json_v)): void =
  case+ slot of ~$R.some(value) => $J.json_free(value) | ~$R.none() => ()

(* A field as it came: missing, or its JSON kind *)
datavtype found =
  | FoundMissing
  | {l:agz}{c:pos}{n:nat | n <= c} FoundString of ($A.arr(byte, l, c), int n)
  | FoundNull
  | FoundList of $J.json_list_v
  | FoundObject of $J.json_entries_v
  | FoundOther

fn _found (slot: $R.option($J.json_v)): found =
  case+ slot of
  | ~$R.none() => FoundMissing()
  | ~$R.some(value) => (case+ value of
    | ~$J.json_str(bytes, n) => FoundString(bytes, n)
    | ~$J.json_null() => FoundNull()
    | ~$J.json_arr(list) => FoundList(list)
    | ~$J.json_obj(entries) => FoundObject(entries)
    | ~$J.json_bool(_) => FoundOther()
    | ~$J.json_num(bytes, _, number) => let
        val () = $A.free<byte>(bytes)
        val () = (case+ number of ~$R.some(_) => () | ~$R.none() => ())
      in FoundOther() end)

(* A field that is a string, not empty *)
fn _text (field: found): $R.result(package_bytes, package_flaw) =
  case+ field of
  | ~FoundString(bytes, n) =>
    if n > 0 then $R.ok(PackageBytes(bytes, n))
    else let val () = $A.free<byte>(bytes) in $R.err(FlawEmpty()) end
  | ~FoundMissing() => $R.err(FlawMissing())
  | ~FoundNull() => $R.err(FlawNotString())
  | ~FoundList(list) => let val () = $J.json_list_free(list) in $R.err(FlawNotString()) end
  | ~FoundObject(entries) => let val () = $J.json_entries_free(entries) in $R.err(FlawNotString()) end
  | ~FoundOther() => $R.err(FlawNotString())

(* Which bytes a text must be all of: decimal digits, or lowercase hex *)
datatype byte_class = DecimalDigits | LowerHexDigits

fun _all_of {l:agz}{c:pos}{n:nat | n <= c}{i:nat | i <= n} .<n - i>.
  (bytes: !$A.arr(byte, l, c), n: int n, i: int i, class: byte_class): bool =
  if i >= n then true
  else let
    val b = byte2int0($A.get<byte>(bytes, i))
    val digit = b >= 48 && b <= 57
    val fits = (case+ class of
      | DecimalDigits() => digit
      | LowerHexDigits() => digit || (b >= 97 && b <= 102)): bool
  in if fits then _all_of(bytes, n, i + 1, class) else false end

(* A text all of a class, the flaw when it is not *)
fn _text_of_class (field: found, class: byte_class, flaw: package_flaw): $R.result(package_bytes, package_flaw) =
  case+ _text(field) of
  | ~$R.ok(text) => let
      val @PackageBytes(bytes, n) = text
      val fits = _all_of(bytes, n, 0, class)
      prval () = fold@(text)
    in if fits then $R.ok(text) else let val () = package_bytes_free(text) in $R.err(flaw) end end
  | ~$R.err(why) => $R.err(why)

(* A time: decimal digits *)
fn _time (field: found): $R.result(package_bytes, package_flaw) =
  _text_of_class(field, DecimalDigits(), FlawNotDigits())

(* A version name: a string, empty, or null *)
fn _version (field: found): $R.result(package_version, package_flaw) =
  case+ field of
  | ~FoundNull() => $R.ok(PackageVersionNone())
  | ~FoundString(bytes, n) =>
    if n > 0 then $R.ok(PackageVersionText(PackageBytes(bytes, n)))
    else let val () = $A.free<byte>(bytes) in $R.ok(PackageVersionEmpty()) end
  | ~FoundMissing() => $R.err(FlawMissing())
  | ~FoundList(list) => let val () = $J.json_list_free(list) in $R.err(FlawNotString()) end
  | ~FoundObject(entries) => let val () = $J.json_entries_free(entries) in $R.err(FlawNotString()) end
  | ~FoundOther() => $R.err(FlawNotString())

(* A rejection's message: a string, possibly empty (a version name that is
   not null) *)
fn _message (field: found): $R.result(package_message, package_flaw) =
  case+ _version(field) of
  | ~$R.ok(version) => (case+ version of
    | ~PackageVersionText(text) => $R.ok(PackageMessageText(text))
    | ~PackageVersionEmpty() => $R.ok(PackageMessageEmpty())
    | ~PackageVersionNone() => $R.err(FlawNotString()))
  | ~$R.err(why) => $R.err(why)

(* A certificate's SHA-256: 64 lowercase hex digits *)
fn _digest (value: $J.json_v): $R.result(package_bytes, package_flaw) =
  case+ _text_of_class(_found($R.some(value)), LowerHexDigits(), FlawNotDigest()) of
  | ~$R.ok(text) => let
      val @PackageBytes(_, n) = text
      val sized = n = 64
      prval () = fold@(text)
    in if sized then $R.ok(text) else let val () = package_bytes_free(text) in $R.err(FlawNotDigest()) end end
  | ~$R.err(_) => $R.err(FlawNotDigest())

(* The certificates after first *)
fun _digests_after {sz:nat} .<sz>.
  (first: package_bytes, rest: $J.json_list(sz)): $R.result([k:pos] package_digests(k), package_flaw) =
  case+ rest of
  | ~$J.json_list_nil() => $R.ok(PackageDigestLast(first))
  | ~$J.json_list_cons(value, more) => (case+ _digest(value) of
    | ~$R.ok(next) => (case+ _digests_after(next, more) of
      | ~$R.ok(digests) => $R.ok(PackageDigestMore(first, digests))
      | ~$R.err(why) => let val () = package_bytes_free(first) in $R.err(why) end)
    | ~$R.err(why) => let
        val () = package_bytes_free(first)
        val () = $J.json_list_free(more)
      in $R.err(why) end)

(* The signing certificates: a list of at least one *)
fn _digests (field: found): $R.result([k:pos] package_digests(k), package_flaw) =
  case+ field of
  | ~FoundList(list) => (case+ list of
    | ~$J.json_list_nil() => $R.err(FlawNoCertificate())
    | ~$J.json_list_cons(value, rest) => (case+ _digest(value) of
      | ~$R.ok(first) => _digests_after(first, rest)
      | ~$R.err(why) => let val () = $J.json_list_free(rest) in $R.err(why) end))
  | ~FoundMissing() => $R.err(FlawMissing())
  | ~FoundString(bytes, _) => let val () = $A.free<byte>(bytes) in $R.err(FlawNotList()) end
  | ~FoundNull() => $R.err(FlawNotList())
  | ~FoundObject(entries) => let val () = $J.json_entries_free(entries) in $R.err(FlawNotList()) end
  | ~FoundOther() => $R.err(FlawNotList())

(* A text JS kept, read as JSON: an object's entries with the value, or what
   is unexpected about it *)
datavtype parsed =
  | ParsedObject of ($J.json_entries_v, estimate_value)
  | ParsedOdd of package_unexpected

(* The entries of a JSON value that is an object *)
fn _object (value: $J.json_v): $R.option($J.json_entries_v) =
  case+ value of
  | ~$J.json_obj(entries) => $R.some(entries)
  | ~$J.json_null() => $R.none()
  | ~$J.json_bool(_) => $R.none()
  | ~$J.json_num(bytes, _, number) => let
      val () = $A.free<byte>(bytes)
      val () = (case+ number of ~$R.some(_) => () | ~$R.none() => ())
    in $R.none() end
  | ~$J.json_str(bytes, _) => let val () = $A.free<byte>(bytes) in $R.none() end
  | ~$J.json_arr(list) => let val () = $J.json_list_free(list) in $R.none() end

(* A text JS wrote as JSON, parsed; the value given back as it came *)
fn _parse {n:nat | n <= 1048576} (said: package_said, kind: estimate_type, blob: dblob(n)): parsed = let
  val n = blob_len(blob)
in
  if n <= 0 then ParsedOdd(PackageUnparsed(said, $J.UnexpectedEnd(0), EstimateValue(kind, TextWhole(FormJson(), blob))))
  else let
    val bytes = $A.alloc<byte>(n)
    val () = blob_read(blob, 0, bytes, n)
    val value = EstimateValue(kind, TextWhole(FormJson(), blob))
    val @(frozen, borrowed) = $A.freeze<byte>(bytes)
    val read = $J.parse_text(borrowed, n)
    val () = $A.drop<byte>(frozen, borrowed)
    val () = $A.free<byte>($A.thaw<byte>(frozen))
  in
    case+ read of
    | ~$R.err(error) => ParsedOdd(PackageUnparsed(said, error, value))
    | ~$R.ok(json) => (case+ _object(json) of
      | ~$R.some(entries) => ParsedObject(entries, value)
      | ~$R.none() => ParsedOdd(PackageNotObject(said, value)))
  end
end

(* A value JS wrote down: parsed when its text is its whole JSON *)
fn _parsed (said: package_said, value: estimate_value): parsed = let
  val ~EstimateValue(kind, text) = value
in
  case+ text of
  | ~TextWhole(form, blob) => (case+ form of
    | FormJson() => _parse(said, kind, blob)
    | FormString() => ParsedOdd(PackageNotJson(said, EstimateValue(kind, TextWhole(form, blob))))
    | FormType() => ParsedOdd(PackageNotJson(said, EstimateValue(kind, TextWhole(form, blob))))
    | FormTypeKept() => ParsedOdd(PackageNotJson(said, EstimateValue(kind, TextWhole(form, blob)))))
  | ~TextCut(form, n, bytes) => ParsedOdd(PackageNotJson(said, EstimateValue(kind, TextCut(form, n, bytes))))
  | ~TextUndefined() => ParsedOdd(PackageNotJson(said, EstimateValue(kind, TextUndefined())))
  | ~TextNotKept() => ParsedOdd(PackageNotJson(said, EstimateValue(kind, TextNotKept())))
end

(* The codes a rejection may have, of either method *)
datatype package_code = CodeNameNotFound | CodeUnexpected | CodeInvalidOptions

(* A rejection: a code a method documents with its message, UNIMPLEMENTED,
   or what is unexpected about it *)
datavtype rejection =
  | RejectedWith of (package_code, package_message, estimate_value)
  | RejectedUnimplemented of estimate_value
  | RejectedOdd of package_unexpected

(* The code a rejection names: one a method documents, UNIMPLEMENTED, or
   none *)
datavtype code_read = CodeIs of package_code | CodeUnimplemented | CodeOther

fn _code (text: package_bytes): code_read = let
  val ~PackageBytes(bytes, n) = text
  val read = (
    if _key_is(bytes, n, "NAME_NOT_FOUND") then CodeIs(CodeNameNotFound())
    else if _key_is(bytes, n, "UNEXPECTED") then CodeIs(CodeUnexpected())
    else if _key_is(bytes, n, "INVALID_OPTIONS") then CodeIs(CodeInvalidOptions())
    else if _key_is(bytes, n, "UNIMPLEMENTED") then CodeUnimplemented()
    else CodeOther()): code_read
  val () = $A.free<byte>(bytes)
in read end

fn _rejected (value: estimate_value): rejection =
  case+ _parsed(SaidRejection(), value) of
  | ~ParsedOdd(odd) => RejectedOdd(odd)
  | ~ParsedObject(entries, value) => let
      val ~Slots(code, message, s2, s3, s4) = _slots(entries, KeysRejection())
      val () = _drop(s2)
      val () = _drop(s3)
      val () = _drop(s4)
    in
      case+ _text(_found(code)) of
      | ~$R.err(why) => let
          val () = _drop(message)
        in RejectedOdd(PackageFieldOdd(SaidRejection(), FieldCode(), why, value)) end
      | ~$R.ok(text) => (case+ _code(text) of
        | ~CodeUnimplemented() => let
            val () = _drop(message)
          in RejectedUnimplemented(value) end
        | ~CodeOther() => let
            val () = _drop(message)
          in RejectedOdd(PackageFieldOdd(SaidRejection(), FieldCode(), FlawCodeUnknown(), value)) end
        | ~CodeIs(known) => (case+ _message(_found(message)) of
          | ~$R.ok(said) => RejectedWith(known, said, value)
          | ~$R.err(why) => RejectedOdd(PackageFieldOdd(SaidRejection(), FieldMessage(), why, value))))
    end

(* What JS's code says the call came to: an answer, a rejection, no plugin,
   or what is unexpected *)
datavtype called =
  | CalledResolved of estimate_value
  | CalledRejected of estimate_value
  | CalledNoPlugin
  | CalledOdd of package_unexpected

implement $P.dispose<called>(call) =
  case+ call of
  | ~CalledResolved(value) => estimate_value_free(value)
  | ~CalledRejected(value) => estimate_value_free(value)
  | ~CalledNoPlugin() => ()
  | ~CalledOdd(odd) => package_unexpected_free(odd)

(* JS's code: 7 no plugin, or where the call was (1 answered, 2 rejected, 3
   looking the plugin up threw, 4 looking the method up threw, 5 the call
   threw, 6 the call gave no promise) plus ten times the two digits of the
   value (estimateKeep's: the form of its text and the number of its
   typeof), its text kept under the call's number in slot 0. Any other code
   is one JS never gives (a code that is not positive has a last digit of 0
   or less) *)
datatype call_shape = ShapeNoPlugin | ShapeStep | ShapeOdd

fn _call_shape (code: int, step: int): call_shape =
  if code = 7 then ShapeNoPlugin()
  else if step < 1 then ShapeOdd()
  else if step > 6 then ShapeOdd()
  else ShapeStep()

fn _called (code: Int, resolver_id: int): called = let
  val step = code - (code / 10) * 10
in
  case+ _call_shape(code, step) of
  | ShapeNoPlugin() => CalledNoPlugin()
  | ShapeOdd() => CalledOdd(PackageCodeOdd(code, estimate_raw_kept(resolver_id, 0)))
  | ShapeStep() => (case+ estimate_value_kept(resolver_id, 0, code / 10) of
    | ~$R.err(text) => CalledOdd(PackageCodeOdd(code, text))
    | ~$R.ok(value) =>
      if step = 1 then CalledResolved(value)
      else if step = 2 then CalledRejected(value)
      else if step = 3 then CalledOdd(PackageThrown(PluginLookupThrew(), value))
      else if step = 4 then CalledOdd(PackageThrown(MethodLookupThrew(), value))
      else if step = 5 then CalledOdd(PackageThrown(CallThrew(), value))
      else CalledOdd(PackageNoPromise(value)))
end

(* The plugin's method (1 getAppPackage, 2 getWebViewPackage) called, what
   it came to decoded *)
fn _call (method: int): $P.promise(called, $P.Chained) = let
  val @(promised, resolver) = $P.create<Int>()
  val id = $P.stash(resolver)
  val () = _bats_js_package_info(id, method)
in $P.and_then<Int><called>(promised, llam (code) => $P.ret<called>(_called(code, id))) end

(* The app's answer: every field as getAppPackage documents it *)
fn _app_fields (value: estimate_value, name: $R.option($J.json_v), version: $R.option($J.json_v),
    first: $R.option($J.json_v), last: $R.option($J.json_v), signing: $R.option($J.json_v)): app_package_outcome =
  case+ _text(_found(name)) of
  | ~$R.err(why) => let
      val () = _drop(version)
      val () = _drop(first)
      val () = _drop(last)
      val () = _drop(signing)
    in AppPackageUnexpected(PackageFieldOdd(SaidAnswer(), FieldPackageName(), why, value)) end
  | ~$R.ok(named) => (case+ _version(_found(version)) of
    | ~$R.err(why) => let
        val () = package_bytes_free(named)
        val () = _drop(first)
        val () = _drop(last)
        val () = _drop(signing)
      in AppPackageUnexpected(PackageFieldOdd(SaidAnswer(), FieldVersionName(), why, value)) end
    | ~$R.ok(versioned) => (case+ _time(_found(first)) of
      | ~$R.err(why) => let
          val () = package_bytes_free(named)
          val () = package_version_free(versioned)
          val () = _drop(last)
          val () = _drop(signing)
        in AppPackageUnexpected(PackageFieldOdd(SaidAnswer(), FieldFirstInstallTime(), why, value)) end
      | ~$R.ok(installed) => (case+ _time(_found(last)) of
        | ~$R.err(why) => let
            val () = package_bytes_free(named)
            val () = package_version_free(versioned)
            val () = package_bytes_free(installed)
            val () = _drop(signing)
          in AppPackageUnexpected(PackageFieldOdd(SaidAnswer(), FieldLastUpdateTime(), why, value)) end
        | ~$R.ok(updated) => (case+ _digests(_found(signing)) of
          | ~$R.err(why) => let
              val () = package_bytes_free(named)
              val () = package_version_free(versioned)
              val () = package_bytes_free(installed)
              val () = package_bytes_free(updated)
            in AppPackageUnexpected(PackageFieldOdd(SaidAnswer(), FieldSigningCertificates(), why, value)) end
          | ~$R.ok(digests) => AppPackageIs(named, versioned, installed, updated, digests, value)))))

fn _app (call: called): app_package_outcome =
  case+ call of
  | ~CalledResolved(value) => (case+ _parsed(SaidAnswer(), value) of
    | ~ParsedObject(entries, value) => let
        val ~Slots(name, version, first, last, signing) = _slots(entries, KeysApp())
      in _app_fields(value, name, version, first, last, signing) end
    | ~ParsedOdd(odd) => AppPackageUnexpected(odd))
  | ~CalledRejected(value) => (case+ _rejected(value) of
    | ~RejectedWith(code, message, value) => (case+ code of
      | CodeNameNotFound() => AppPackageRefused(AppNameNotFound(), message, value)
      | CodeUnexpected() => AppPackageRefused(AppUnexpected(), message, value)
      | CodeInvalidOptions() => AppPackageRefused(AppInvalidOptions(), message, value))
    | ~RejectedUnimplemented(value) => AppPackageUnimplemented($R.some(value))
    | ~RejectedOdd(odd) => AppPackageUnexpected(odd))
  | ~CalledNoPlugin() => AppPackageUnimplemented($R.none())
  | ~CalledOdd(odd) => AppPackageUnexpected(odd)

(* The WebView's package, when it is an object: every field as
   getWebViewPackage documents it *)
fn _webview_fields (value: estimate_value, entries: $J.json_entries_v): webview_package_outcome = let
  val ~Slots(name, version, s2, last, s4) = _slots(entries, KeysWebViewPackage())
  val () = _drop(s2)
  val () = _drop(s4)
in
  case+ _text(_found(name)) of
  | ~$R.err(why) => let
      val () = _drop(version)
      val () = _drop(last)
    in WebViewPackageUnexpected(PackageFieldOdd(SaidAnswer(), FieldPackageName(), why, value)) end
  | ~$R.ok(named) => (case+ _version(_found(version)) of
    | ~$R.err(why) => let
        val () = package_bytes_free(named)
        val () = _drop(last)
      in WebViewPackageUnexpected(PackageFieldOdd(SaidAnswer(), FieldVersionName(), why, value)) end
    | ~$R.ok(versioned) => (case+ _time(_found(last)) of
      | ~$R.err(why) => let
          val () = package_bytes_free(named)
          val () = package_version_free(versioned)
        in WebViewPackageUnexpected(PackageFieldOdd(SaidAnswer(), FieldLastUpdateTime(), why, value)) end
      | ~$R.ok(updated) => WebViewPackageIs(named, versioned, updated, value)))
end

(* The WebView answer's webViewPackage: an object, or null for none *)
fn _webview_answer (value: estimate_value, field: found): webview_package_outcome =
  case+ field of
  | ~FoundObject(entries) => _webview_fields(value, entries)
  | ~FoundNull() => WebViewPackageNone(value)
  | ~FoundMissing() => WebViewPackageUnexpected(PackageFieldOdd(SaidAnswer(), FieldWebViewPackage(), FlawMissing(), value))
  | ~FoundString(bytes, _) => let
      val () = $A.free<byte>(bytes)
    in WebViewPackageUnexpected(PackageFieldOdd(SaidAnswer(), FieldWebViewPackage(), FlawNotObject(), value)) end
  | ~FoundList(list) => let
      val () = $J.json_list_free(list)
    in WebViewPackageUnexpected(PackageFieldOdd(SaidAnswer(), FieldWebViewPackage(), FlawNotObject(), value)) end
  | ~FoundOther() => WebViewPackageUnexpected(PackageFieldOdd(SaidAnswer(), FieldWebViewPackage(), FlawNotObject(), value))

fn _webview (call: called): webview_package_outcome =
  case+ call of
  | ~CalledResolved(value) => (case+ _parsed(SaidAnswer(), value) of
    | ~ParsedObject(entries, value) => let
        val ~Slots(webview, s1, s2, s3, s4) = _slots(entries, KeysWebView())
        val () = _drop(s1)
        val () = _drop(s2)
        val () = _drop(s3)
        val () = _drop(s4)
      in _webview_answer(value, _found(webview)) end
    | ~ParsedOdd(odd) => WebViewPackageUnexpected(odd))
  | ~CalledRejected(value) => (case+ _rejected(value) of
    | ~RejectedWith(code, message, value) => (case+ code of
      | CodeNameNotFound() => let
          val () = package_message_free(message)
        in WebViewPackageUnexpected(PackageFieldOdd(SaidRejection(), FieldCode(), FlawCodeNotThisMethod(), value)) end
      | CodeUnexpected() => WebViewPackageRefused(WebViewUnexpected(), message, value)
      | CodeInvalidOptions() => WebViewPackageRefused(WebViewInvalidOptions(), message, value))
    | ~RejectedUnimplemented(value) => WebViewPackageUnimplemented($R.some(value))
    | ~RejectedOdd(odd) => WebViewPackageUnexpected(odd))
  | ~CalledNoPlugin() => WebViewPackageUnimplemented($R.none())
  | ~CalledOdd(odd) => WebViewPackageUnexpected(odd)

(* An outcome nobody took: its bytes and texts freed *)
implement $P.dispose<app_package_outcome>(outcome) =
  case+ outcome of
  | ~AppPackageIs(name, version, installed, updated, digests, value) => let
      val () = package_bytes_free(name)
      val () = package_version_free(version)
      val () = package_bytes_free(installed)
      val () = package_bytes_free(updated)
      val () = package_digests_free(digests)
    in estimate_value_free(value) end
  | ~AppPackageRefused(_, message, value) => let
      val () = package_message_free(message)
    in estimate_value_free(value) end
  | ~AppPackageUnimplemented(value) => (case+ value of
    | ~$R.some(rejection) => estimate_value_free(rejection)
    | ~$R.none() => ())
  | ~AppPackageUnexpected(odd) => package_unexpected_free(odd)

implement $P.dispose<webview_package_outcome>(outcome) =
  case+ outcome of
  | ~WebViewPackageIs(name, version, updated, value) => let
      val () = package_bytes_free(name)
      val () = package_version_free(version)
      val () = package_bytes_free(updated)
    in estimate_value_free(value) end
  | ~WebViewPackageNone(value) => estimate_value_free(value)
  | ~WebViewPackageRefused(_, message, value) => let
      val () = package_message_free(message)
    in estimate_value_free(value) end
  | ~WebViewPackageUnimplemented(value) => (case+ value of
    | ~$R.some(rejection) => estimate_value_free(rejection)
    | ~$R.none() => ())
  | ~WebViewPackageUnexpected(odd) => package_unexpected_free(odd)

(* JS's presence code: 1 there, 2 not there, 3 the lookup threw, plus 10
   times the two digits of what threw (its text kept under the number -1,
   in slot 1: the storage estimate's presence keeps slot 0); any other is
   one JS never gives *)
fn _presence (): package_presence = let
  val code = _bats_js_package_info_available()
  val step = code - (code / 10) * 10
in
  if code = 1 then PackageAvailable()
  else if code = 2 then PackageNotAvailable()
  else if step <> 3 then PackagePresenceUnexpected(code, estimate_raw_kept(~1, 1))
  else (case+ estimate_value_kept(~1, 1, code / 10) of
    | ~$R.ok(what) => PackagePresenceThrown(what)
    | ~$R.err(text) => PackagePresenceUnexpected(code, text))
end

implement app_package_available() = _presence()

implement webview_package_available() = _presence()

implement app_package_answer() =
  $P.and_then<called><app_package_outcome>(_call(1), llam (call) => $P.ret<app_package_outcome>(_app(call)))

implement webview_package_answer() =
  $P.and_then<called><webview_package_outcome>(_call(2), llam (call) => $P.ret<webview_package_outcome>(_webview(call)))

end (* #target wasm *)
