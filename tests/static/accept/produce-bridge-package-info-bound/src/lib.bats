#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The package-info forms have their own bounds, and the storage estimate
   forms keep theirs (the overlap rule, bridge#253): a builder with exactly
   179787 bytes of room (181787 for the app) is enough for
   produce_bridge_package_info and produce_bridge_app_package_info, and
   produce_bridge_storage_estimate and produce_bridge_app_storage_estimate
   still fit their 177274 and 179274 *)
fn storage_estimate_plain {n:nat | n + 177274 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 177274] $BU.builder(m)): void =
  $B.produce_bridge_storage_estimate(b)

fn storage_estimate_app {n:nat | n + 179274 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 179274] $BU.builder(m)): void =
  $B.produce_bridge_app_storage_estimate(b, "app.wasm", "bats-root")

fn package_info_plain {n:nat | n + 179787 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 179787] $BU.builder(m)): void =
  $B.produce_bridge_package_info(b)

fn package_info_app {n:nat | n + 181787 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 181787] $BU.builder(m)): void =
  $B.produce_bridge_app_package_info(b, "app.wasm", "bats-root")
