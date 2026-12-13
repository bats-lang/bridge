#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The kv forms have their own bounds, and the store file forms keep theirs
   (the overlap rule, bridge#253): a builder with exactly 156279 bytes of room
   (158279 for the app) is enough for produce_bridge_kv and produce_bridge_app_kv,
   and produce_bridge_store_file still fits its 153979 *)
fn store_plain {n:nat | n + 153979 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 153979] $BU.builder(m)): void =
  $B.produce_bridge_store_file(b)

fn kv_plain {n:nat | n + 156279 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 156279] $BU.builder(m)): void =
  $B.produce_bridge_kv(b)

fn kv_app {n:nat | n + 158279 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 158279] $BU.builder(m)): void =
  $B.produce_bridge_app_kv(b, "app.wasm", "bats-root")
