#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The kv forms have their own bounds, and the store file forms keep theirs
   (the overlap rule, bridge#253): a builder with exactly 160529 bytes of room
   (162529 for the app) is enough for produce_bridge_kv and produce_bridge_app_kv,
   and produce_bridge_store_file still fits its 156229 *)
fn store_plain {n:nat | n + 156229 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 156229] $BU.builder(m)): void =
  $B.produce_bridge_store_file(b)

fn kv_plain {n:nat | n + 160529 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 160529] $BU.builder(m)): void =
  $B.produce_bridge_kv(b)

fn kv_app {n:nat | n + 162529 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 162529] $BU.builder(m)): void =
  $B.produce_bridge_app_kv(b, "app.wasm", "bats-root")
