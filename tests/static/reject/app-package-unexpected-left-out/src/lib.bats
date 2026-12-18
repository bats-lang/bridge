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

(* The app's package with the answer the atom does not recognise left out:
   the app would not say that the plugin answered something it cannot use *)
fn f (a: $PI.app_package_outcome): void =
  case+ a of
  | ~$PI.AppPackageIs(name, version, installed, updated, digests, v) => let
      val () = $PI.package_bytes_free(name)
      val () = $PI.package_version_free(version)
      val () = $PI.package_bytes_free(installed)
      val () = $PI.package_bytes_free(updated)
      val () = $PI.package_digests_free(digests)
    in $SE.estimate_value_free(v) end
  | ~$PI.AppPackageRefused(code, message, v) => let
      val () = code_said(code)
      val () = $PI.package_message_free(message)
    in $SE.estimate_value_free(v) end
  | ~$PI.AppPackageUnimplemented(r) => rejection_free(r)

fn g (): void =
  $P.finish<$PI.app_package_outcome>($PI.app_package_answer(), llam (a) => f(a))
