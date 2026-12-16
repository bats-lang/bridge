#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The outside keys forms have their own bounds, and the store outside forms
   keep theirs (the overlap rule, bridge#253): a builder with exactly 174081
   bytes of room (176081 for the app) is enough for produce_bridge_outside_keys
   and produce_bridge_app_outside_keys, and produce_bridge_store_outside and
   produce_bridge_app_store_outside still fit their 171409 and 173409 *)
fn store_outside_plain {n:nat | n + 171409 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 171409] $BU.builder(m)): void =
  $B.produce_bridge_store_outside(b)

fn store_outside_app {n:nat | n + 173409 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 173409] $BU.builder(m)): void =
  $B.produce_bridge_app_store_outside(b, "app.wasm", "bats-root")

fn outside_keys_plain {n:nat | n + 174081 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 174081] $BU.builder(m)): void =
  $B.produce_bridge_outside_keys(b)

fn outside_keys_app {n:nat | n + 176081 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 176081] $BU.builder(m)): void =
  $B.produce_bridge_app_outside_keys(b, "app.wasm", "bats-root")
