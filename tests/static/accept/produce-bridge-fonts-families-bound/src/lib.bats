#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The fonts families forms have their own bounds, and the outside answer forms
   keep theirs (the overlap rule, bridge#253): a builder with exactly 149599
   bytes of room (151599 for the app) is enough for produce_bridge_fonts_families
   and produce_bridge_app_fonts_families, and produce_bridge_outside_answer still
   fits its 147349 *)
fn answer_plain {n:nat | n + 147349 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 147349] $BU.builder(m)): void =
  $B.produce_bridge_outside_answer(b)

fn families_plain {n:nat | n + 149599 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 149599] $BU.builder(m)): void =
  $B.produce_bridge_fonts_families(b)

fn families_app {n:nat | n + 151599 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 151599] $BU.builder(m)): void =
  $B.produce_bridge_app_fonts_families(b, "app.wasm", "bats-root")
