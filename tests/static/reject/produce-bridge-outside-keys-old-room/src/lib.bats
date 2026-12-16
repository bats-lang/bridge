#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The outside keys form emits more than the store outside form: a builder
   with only the room of that form (171409 bytes) is not enough for it *)
fn f {n:nat | n + 171409 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= 174081] $BU.builder(m)): void =
  $B.produce_bridge_outside_keys(b)
