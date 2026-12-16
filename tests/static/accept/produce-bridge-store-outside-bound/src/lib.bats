#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The store outside forms have their own bounds, and the kv update forms keep
   theirs (the overlap rule, bridge#253): a builder with exactly 171409 bytes of
   room (173409 for the app) is enough for produce_bridge_store_outside and
   produce_bridge_app_store_outside, and produce_bridge_kv_update still fits its
   167629 *)
fn kv_update_plain {n:nat | n + 167629 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 167629] $BU.builder(m)): void =
  $B.produce_bridge_kv_update(b)

fn store_outside_plain {n:nat | n + 171409 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 171409] $BU.builder(m)): void =
  $B.produce_bridge_store_outside(b)

fn store_outside_app {n:nat | n + 173409 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 173409] $BU.builder(m)): void =
  $B.produce_bridge_app_store_outside(b, "app.wasm", "bats-root")
