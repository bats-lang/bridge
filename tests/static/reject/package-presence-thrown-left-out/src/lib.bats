#include "share/atspre_staload.hats"
#use array as A
#use json as J
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload SE = "wasm.bats-packages.dev/bridge/src/storage_estimate.bats"
staload PI = "wasm.bats-packages.dev/bridge/src/package_info.bats"

(* The presence with a lookup that threw left out *)
fn f (a: $PI.package_presence): void =
  case+ a of
  | ~$PI.PackageAvailable() => ()
  | ~$PI.PackageNotAvailable() => ()
  | ~$PI.PackagePresenceUnexpected(_, text) => (case+ text of ~$R.some(raw) => $SE.estimate_raw_free(raw) | ~$R.none() => ())

fn g (): void = f($PI.app_package_available())
