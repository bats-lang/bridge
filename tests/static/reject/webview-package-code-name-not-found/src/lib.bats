#include "share/atspre_staload.hats"
#use array as A
#use json as J
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload SE = "wasm.bats-packages.dev/bridge/src/storage_estimate.bats"
staload PI = "wasm.bats-packages.dev/bridge/src/package_info.bats"

(* getWebViewPackage documents no NAME_NOT_FOUND: its code has no such
   constructor, so a refusal with one cannot be made *)
fn f (): $PI.webview_package_code = $PI.AppNameNotFound()
