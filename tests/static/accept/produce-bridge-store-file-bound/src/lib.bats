#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The store file forms have their own bounds, and the outside answer forms keep
   theirs (the overlap rule, bridge#253): a builder with exactly 152479 bytes of
   room (154479 for the app) is enough for produce_bridge_store_file and
   produce_bridge_app_store_file, and produce_bridge_outside_answer still fits
   its 147349 *)
fn answer_plain {n:nat | n + 147349 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 147349] $BU.builder(m)): void =
  $B.produce_bridge_outside_answer(b)

fn store_plain {n:nat | n + 152479 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 152479] $BU.builder(m)): void =
  $B.produce_bridge_store_file(b)

fn store_app {n:nat | n + 154479 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 154479] $BU.builder(m)): void =
  $B.produce_bridge_app_store_file(b, "app.wasm", "bats-root")
