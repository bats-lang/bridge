#target wasm binary
#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload SE = "wasm.bats-packages.dev/bridge/src/storage_estimate.bats"
staload PI = "wasm.bats-packages.dev/bridge/src/package_info.bats"
#use json as J
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"
staload WI = "wasm.bats-packages.dev/bridge/src/window.bats"

(* The package-info plugin's atoms (bridge#344): the app says whether the
   plugin is there for each atom, asks for the app's package and then for the
   WebView's (whether or not it is there, so no plugin is an answer too), and
   logs each answer as its constructor with every field and value it holds
   (a value: its typeof, the form of its text and the text), then done.
   check.mjs plays the plugin in each way it can answer *)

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


(* The first n bytes of a package text as the next log line, and freed *)
fn say_bytes (text: $PI.package_bytes): void = let
  val ~$PI.PackageBytes(bytes, n) = text
  val @(fz, b) = $A.freeze<byte>(bytes)
in
  if n <= 4096 then let
    val @(left, right) = $A.borrow_split<byte>(fz, b, n)
    val () = $WI.log($WI.Info(), left, n)
    val () = $A.drop<byte>(fz, $A.borrow_join<byte>(fz, left, right))
  in $A.free<byte>($A.thaw<byte>(fz)) end
  else let
    val () = say("text: long, bytes:")
    val () = say_count(n)
    val @(left, right) = $A.borrow_split<byte>(fz, b, 64)
    val () = $WI.log($WI.Info(), left, 64)
    val () = $A.drop<byte>(fz, $A.borrow_join<byte>(fz, left, right))
  in $A.free<byte>($A.thaw<byte>(fz)) end
end

fn say_version (v: $PI.package_version): void =
  case+ v of
  | ~$PI.PackageVersionNone() => say("version: none")
  | ~$PI.PackageVersionEmpty() => say("version: empty")
  | ~$PI.PackageVersionText(t) => let val () = say("version:") in say_bytes(t) end

fn say_message (m: $PI.package_message): void =
  case+ m of
  | ~$PI.PackageMessageEmpty() => say("message: empty")
  | ~$PI.PackageMessageText(t) => let val () = say("message:") in say_bytes(t) end

fun say_digests {k:nat} .<k>. (d: $PI.package_digests(k)): void =
  case+ d of
  | ~$PI.PackageDigestLast(t) => let val () = say("certificate (the last):") in say_bytes(t) end
  | ~$PI.PackageDigestMore(t, rest) => let
      val () = say("certificate:")
      val () = say_bytes(t)
    in say_digests(rest) end

fn say_said (s: $PI.package_said): void =
  case+ s of
  | $PI.SaidAnswer() => say("of the answer:")
  | $PI.SaidRejection() => say("of the rejection:")

fn say_field (f: $PI.package_field): void =
  case+ f of
  | $PI.FieldPackageName() => say("field: packageName")
  | $PI.FieldVersionName() => say("field: versionName")
  | $PI.FieldFirstInstallTime() => say("field: firstInstallTime")
  | $PI.FieldLastUpdateTime() => say("field: lastUpdateTime")
  | $PI.FieldSigningCertificates() => say("field: signingCertificatesSha256")
  | $PI.FieldWebViewPackage() => say("field: webViewPackage")
  | $PI.FieldCode() => say("field: code")
  | $PI.FieldMessage() => say("field: message")

fn say_flaw (f: $PI.package_flaw): void =
  case+ f of
  | $PI.FlawMissing() => say("flaw: missing")
  | $PI.FlawNotString() => say("flaw: not a string")
  | $PI.FlawEmpty() => say("flaw: empty")
  | $PI.FlawNotDigits() => say("flaw: not decimal digits")
  | $PI.FlawNotList() => say("flaw: not a list")
  | $PI.FlawNoCertificate() => say("flaw: no certificate")
  | $PI.FlawNotDigest() => say("flaw: not a SHA-256 in lowercase hex")
  | $PI.FlawNotObject() => say("flaw: neither an object nor null")
  | $PI.FlawCodeUnknown() => say("flaw: a code no method documents")
  | $PI.FlawCodeNotThisMethod() => say("flaw: a code another method documents")

fn say_unexpected (u: $PI.package_unexpected): void =
  case+ u of
  | ~$PI.PackageNotJson(s, v) => let
      val () = say("unexpected: not JSON")
      val () = say_said(s)
    in say_value(v) end
  | ~$PI.PackageUnparsed(s, e, v) => let
      val () = say("unexpected: JSON the json package does not parse, at:")
      val at = $J.parse_error_pos(e)
      val () = (if at >= 0 then say_count(at) else say("negative"))
      val () = say_said(s)
    in say_value(v) end
  | ~$PI.PackageNotObject(s, v) => let
      val () = say("unexpected: not an object")
      val () = say_said(s)
    in say_value(v) end
  | ~$PI.PackageFieldOdd(s, f, flaw, v) => let
      val () = say("unexpected: a field")
      val () = say_field(f)
      val () = say_flaw(flaw)
      val () = say_said(s)
    in say_value(v) end
  | ~$PI.PackageThrown(t, v) => let
      val () = (case+ t of
        | $PI.PluginLookupThrew() => say("unexpected: looking the plugin up threw")
        | $PI.MethodLookupThrew() => say("unexpected: looking the method up threw")
        | $PI.CallThrew() => say("unexpected: the call threw"))
    in say_value(v) end
  | ~$PI.PackageNoPromise(v) => let val () = say("unexpected: no promise") in say_value(v) end
  | ~$PI.PackageCodeOdd(code, text) => let
      val () = say("unexpected: a code JS never gives:")
      val () = (if code >= 0 then say_count(code) else say("negative"))
    in say_raw(text) end

fn say_unimplemented (r: $R.option($SE.estimate_value)): void =
  case+ r of
  | ~$R.none() => say("no plugin")
  | ~$R.some(v) => let val () = say("rejected with UNIMPLEMENTED:") in say_value(v) end

fn app_taken (a: $PI.app_package_outcome): void =
  case+ a of
  | ~$PI.AppPackageIs(name, version, installed, updated, digests, v) => let
      val () = say("app: is")
      val () = say("name:")
      val () = say_bytes(name)
      val () = say_version(version)
      val () = say("first install:")
      val () = say_bytes(installed)
      val () = say("last update:")
      val () = say_bytes(updated)
      val () = say_digests(digests)
      val () = say("answer:")
    in say_value(v) end
  | ~$PI.AppPackageRefused(code, message, v) => let
      val () = (case+ code of
        | $PI.AppNameNotFound() => say("app: refused, NAME_NOT_FOUND")
        | $PI.AppUnexpected() => say("app: refused, UNEXPECTED")
        | $PI.AppInvalidOptions() => say("app: refused, INVALID_OPTIONS"))
      val () = say_message(message)
      val () = say("rejection:")
    in say_value(v) end
  | ~$PI.AppPackageUnimplemented(r) => let val () = say("app: unimplemented") in say_unimplemented(r) end
  | ~$PI.AppPackageUnexpected(u) => let val () = say("app: unexpected") in say_unexpected(u) end

fn webview_taken (a: $PI.webview_package_outcome): void =
  case+ a of
  | ~$PI.WebViewPackageIs(name, version, updated, v) => let
      val () = say("webview: is")
      val () = say("name:")
      val () = say_bytes(name)
      val () = say_version(version)
      val () = say("last update:")
      val () = say_bytes(updated)
      val () = say("answer:")
    in say_value(v) end
  | ~$PI.WebViewPackageNone(v) => let val () = say("webview: none") in say_value(v) end
  | ~$PI.WebViewPackageRefused(code, message, v) => let
      val () = (case+ code of
        | $PI.WebViewUnexpected() => say("webview: refused, UNEXPECTED")
        | $PI.WebViewInvalidOptions() => say("webview: refused, INVALID_OPTIONS"))
      val () = say_message(message)
      val () = say("rejection:")
    in say_value(v) end
  | ~$PI.WebViewPackageUnimplemented(r) => let val () = say("webview: unimplemented") in say_unimplemented(r) end
  | ~$PI.WebViewPackageUnexpected(u) => let val () = say("webview: unexpected") in say_unexpected(u) end

fn presence {n:pos | n < 256} (who: string n, p: $PI.package_presence): void = let
  val () = say(who)
in
  case+ p of
  | ~$PI.PackageAvailable() => say("available")
  | ~$PI.PackageNotAvailable() => say("not available")
  | ~$PI.PackagePresenceThrown(v) => let
      val () = say("presence: the lookup threw")
    in say_value(v) end
  | ~$PI.PackagePresenceUnexpected(code, text) => let
      val () = say("presence: unexpected, code:")
      val () = (if code >= 0 then say_count(code) else say("negative"))
    in say_raw(text) end
end

implement main0 () = let
  val () = presence("app package:", $PI.app_package_available())
  val () = presence("webview package:", $PI.webview_package_available())
in
  $P.finish<$PI.app_package_outcome>($PI.app_package_answer(), llam (a) => let
    val () = app_taken(a)
  in
    $P.finish<$PI.webview_package_outcome>($PI.webview_package_answer(), llam (w) => let
      val () = webview_taken(w)
    in say("done") end)
  end)
end
