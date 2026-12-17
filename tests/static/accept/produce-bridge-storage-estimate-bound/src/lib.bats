#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The storage estimate forms have their own bounds, and the outside keys forms
   keep theirs (the overlap rule, bridge#253): a builder with exactly 177274
   bytes of room (179274 for the app) is enough for produce_bridge_storage_estimate
   and produce_bridge_app_storage_estimate, and produce_bridge_outside_keys and
   produce_bridge_app_outside_keys still fit their 174081 and 176081 *)
fn outside_keys_plain {n:nat | n + 174081 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 174081] $BU.builder(m)): void =
  $B.produce_bridge_outside_keys(b)

fn outside_keys_app {n:nat | n + 176081 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 176081] $BU.builder(m)): void =
  $B.produce_bridge_app_outside_keys(b, "app.wasm", "bats-root")

fn storage_estimate_plain {n:nat | n + 177274 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 177274] $BU.builder(m)): void =
  $B.produce_bridge_storage_estimate(b)

fn storage_estimate_app {n:nat | n + 179274 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 179274] $BU.builder(m)): void =
  $B.produce_bridge_app_storage_estimate(b, "app.wasm", "bats-root")
