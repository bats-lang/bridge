#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The ATTACH_SHADOW forms have their own bounds, and the package-info forms
   keep theirs (the overlap rule, bridge#253): a builder with exactly 181087
   bytes of room (183087 for the app) is enough for produce_bridge_attach_shadow
   and produce_bridge_app_attach_shadow, and produce_bridge_package_info and
   produce_bridge_app_package_info still fit their 179787 and 181787 *)
fn package_info_plain {n:nat | n + 179787 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 179787] $BU.builder(m)): void =
  $B.produce_bridge_package_info(b)

fn package_info_app {n:nat | n + 181787 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 181787] $BU.builder(m)): void =
  $B.produce_bridge_app_package_info(b, "app.wasm", "bats-root")

fn attach_shadow_plain {n:nat | n + 181087 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 181087] $BU.builder(m)): void =
  $B.produce_bridge_attach_shadow(b)

fn attach_shadow_app {n:nat | n + 183087 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 183087] $BU.builder(m)): void =
  $B.produce_bridge_app_attach_shadow(b, "app.wasm", "bats-root")
