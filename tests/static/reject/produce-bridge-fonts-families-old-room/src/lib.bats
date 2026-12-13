#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The fonts families form emits more than the outside answer form: a builder
   with only the room of the outside answer form (147349 bytes) is not enough
   for it *)
fn f {n:nat | n + 147349 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 149599] $BU.builder(m)): void =
  $B.produce_bridge_fonts_families(b)
