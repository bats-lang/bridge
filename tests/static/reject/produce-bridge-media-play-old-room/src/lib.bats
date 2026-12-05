#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The media play form emits more than the book form: a builder with only the
   room of the book form (144499 bytes) is not enough for it *)
fn f {n:nat | n + 144499 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 145499] $BU.builder(m)): void =
  $B.produce_bridge_media_play(b)
