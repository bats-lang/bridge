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

(* The WebView's package with the platform's none left out: the app would
   take no WebView package for something else *)
fn f (a: $PI.webview_package_outcome): void =
  case+ a of
  | ~$PI.WebViewPackageIs(name, version, updated, v) => let
      val () = $PI.package_bytes_free(name)
      val () = $PI.package_version_free(version)
      val () = $PI.package_bytes_free(updated)
    in $SE.estimate_value_free(v) end
  | ~$PI.WebViewPackageRefused(code, message, v) => let
      val () = webview_code_said(code)
      val () = $PI.package_message_free(message)
    in $SE.estimate_value_free(v) end
  | ~$PI.WebViewPackageUnimplemented(r) => rejection_free(r)
  | ~$PI.WebViewPackageUnexpected(u) => $PI.package_unexpected_free(u)

fn g (): void =
  $P.finish<$PI.webview_package_outcome>($PI.webview_package_answer(), llam (a) => f(a))
