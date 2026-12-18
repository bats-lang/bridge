#include "share/atspre_staload.hats"
#use array as A
#use json as J
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload SE = "wasm.bats-packages.dev/bridge/src/storage_estimate.bats"
staload PI = "wasm.bats-packages.dev/bridge/src/package_info.bats"

fn rejection_free (r: $R.option($SE.estimate_value)): void =
  case+ r of ~$R.some(v) => $SE.estimate_value_free(v) | ~$R.none() => ()

fn code_said (code: $PI.app_package_code): void =
  case+ code of
  | $PI.AppNameNotFound() => ()
  | $PI.AppUnexpected() => ()
  | $PI.AppInvalidOptions() => ()

fn webview_code_said (code: $PI.webview_package_code): void =
  case+ code of
  | $PI.WebViewUnexpected() => ()
  | $PI.WebViewInvalidOptions() => ()

(* Every answer of the package-info atoms, matched: the app's package, the
   WebView's, the presence, and what is unexpected, every field and flaw
   named (bridge#344) *)
fun digests_said {k:nat} .<k>. (d: $PI.package_digests(k)): void =
  case+ d of
  | ~$PI.PackageDigestLast(t) => $PI.package_bytes_free(t)
  | ~$PI.PackageDigestMore(t, rest) => let val () = $PI.package_bytes_free(t) in digests_said(rest) end

fn version_said (v: $PI.package_version): void =
  case+ v of
  | ~$PI.PackageVersionNone() => ()
  | ~$PI.PackageVersionEmpty() => ()
  | ~$PI.PackageVersionText(t) => $PI.package_bytes_free(t)

fn message_said (m: $PI.package_message): void =
  case+ m of
  | ~$PI.PackageMessageEmpty() => ()
  | ~$PI.PackageMessageText(t) => $PI.package_bytes_free(t)

fn field_said (f: $PI.package_field): int =
  case+ f of
  | $PI.FieldPackageName() => 0 | $PI.FieldVersionName() => 1 | $PI.FieldFirstInstallTime() => 2
  | $PI.FieldLastUpdateTime() => 3 | $PI.FieldSigningCertificates() => 4 | $PI.FieldWebViewPackage() => 5
  | $PI.FieldCode() => 6 | $PI.FieldMessage() => 7

fn flaw_said (f: $PI.package_flaw): int =
  case+ f of
  | $PI.FlawMissing() => 0 | $PI.FlawNotString() => 1 | $PI.FlawEmpty() => 2 | $PI.FlawNotDigits() => 3
  | $PI.FlawNotList() => 4 | $PI.FlawNoCertificate() => 5 | $PI.FlawNotDigest() => 6 | $PI.FlawNotObject() => 7
  | $PI.FlawCodeUnknown() => 8 | $PI.FlawCodeNotThisMethod() => 9

fn said_said (s: $PI.package_said): int =
  case+ s of $PI.SaidAnswer() => 0 | $PI.SaidRejection() => 1

fn throw_said (t: $PI.package_throw): int =
  case+ t of $PI.PluginLookupThrew() => 0 | $PI.MethodLookupThrew() => 1 | $PI.CallThrew() => 2

fn unexpected_said (u: $PI.package_unexpected): void =
  case+ u of
  | ~$PI.PackageNotJson(s, v) => let val _ = said_said(s) in $SE.estimate_value_free(v) end
  | ~$PI.PackageUnparsed(s, e, v) => let
      val _ = said_said(s)
      val _ = $J.parse_error_pos(e)
    in $SE.estimate_value_free(v) end
  | ~$PI.PackageNotObject(s, v) => let val _ = said_said(s) in $SE.estimate_value_free(v) end
  | ~$PI.PackageFieldOdd(s, f, flaw, v) => let
      val _ = said_said(s)
      val _ = field_said(f)
      val _ = flaw_said(flaw)
    in $SE.estimate_value_free(v) end
  | ~$PI.PackageThrown(t, v) => let val _ = throw_said(t) in $SE.estimate_value_free(v) end
  | ~$PI.PackageNoPromise(v) => $SE.estimate_value_free(v)
  | ~$PI.PackageCodeOdd(_, text) => (case+ text of ~$R.some(raw) => $SE.estimate_raw_free(raw) | ~$R.none() => ())

fn app (a: $PI.app_package_outcome): void =
  case+ a of
  | ~$PI.AppPackageIs(name, version, installed, updated, digests, v) => let
      val () = $PI.package_bytes_free(name)
      val () = version_said(version)
      val () = $PI.package_bytes_free(installed)
      val () = $PI.package_bytes_free(updated)
      val () = digests_said(digests)
    in $SE.estimate_value_free(v) end
  | ~$PI.AppPackageRefused(code, message, v) => let
      val () = code_said(code)
      val () = message_said(message)
    in $SE.estimate_value_free(v) end
  | ~$PI.AppPackageUnimplemented(r) => rejection_free(r)
  | ~$PI.AppPackageUnexpected(u) => unexpected_said(u)

fn webview (a: $PI.webview_package_outcome): void =
  case+ a of
  | ~$PI.WebViewPackageIs(name, version, updated, v) => let
      val () = $PI.package_bytes_free(name)
      val () = $PI.package_version_free(version)
      val () = $PI.package_bytes_free(updated)
    in $SE.estimate_value_free(v) end
  | ~$PI.WebViewPackageNone(v) => $SE.estimate_value_free(v)
  | ~$PI.WebViewPackageRefused(code, message, v) => let
      val () = webview_code_said(code)
      val () = $PI.package_message_free(message)
    in $SE.estimate_value_free(v) end
  | ~$PI.WebViewPackageUnimplemented(r) => rejection_free(r)
  | ~$PI.WebViewPackageUnexpected(u) => $PI.package_unexpected_free(u)

fn presence (a: $PI.package_presence): void =
  case+ a of
  | ~$PI.PackageAvailable() => ()
  | ~$PI.PackageNotAvailable() => ()
  | ~$PI.PackagePresenceThrown(v) => $SE.estimate_value_free(v)
  | ~$PI.PackagePresenceUnexpected(_, text) => (case+ text of ~$R.some(raw) => $SE.estimate_raw_free(raw) | ~$R.none() => ())

fn ask (): void = let
  val () = presence($PI.app_package_available())
  val () = presence($PI.webview_package_available())
  val () = $P.finish<$PI.app_package_outcome>($PI.app_package_answer(), llam (a) => app(a))
in $P.finish<$PI.webview_package_outcome>($PI.webview_package_answer(), llam (w) => webview(w)) end
