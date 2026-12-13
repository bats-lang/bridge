#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The kv forms have their own bounds, and the store file forms keep theirs
   (the overlap rule, bridge#253): a builder with exactly 154779 bytes of room
   (156779 for the app) is enough for produce_bridge_kv and produce_bridge_app_kv,
   and produce_bridge_store_file still fits its 152479 *)
fn store_plain {n:nat | n + 152479 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 152479] $BU.builder(m)): void =
  $B.produce_bridge_store_file(b)

fn kv_plain {n:nat | n + 154779 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 154779] $BU.builder(m)): void =
  $B.produce_bridge_kv(b)

fn kv_app {n:nat | n + 156779 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 156779] $BU.builder(m)): void =
  $B.produce_bridge_app_kv(b, "app.wasm", "bats-root")
