#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The kv update forms have their own bounds, and the kv forms keep theirs (the
   overlap rule, bridge#253): a builder with exactly 167529 bytes of room (169529
   for the app) is enough for produce_bridge_kv_update and
   produce_bridge_app_kv_update, and produce_bridge_kv still fits its 164229 *)
fn kv_plain {n:nat | n + 164229 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 164229] $BU.builder(m)): void =
  $B.produce_bridge_kv(b)

fn kv_update_plain {n:nat | n + 167529 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 167529] $BU.builder(m)): void =
  $B.produce_bridge_kv_update(b)

fn kv_update_app {n:nat | n + 169529 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 169529] $BU.builder(m)): void =
  $B.produce_bridge_app_kv_update(b, "app.wasm", "bats-root")
