#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The store outside form emits more than the kv update form: a builder with
   only the room of that form (167629 bytes) is not enough for it *)
fn f {n:nat | n + 167629 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= 171409] $BU.builder(m)): void =
  $B.produce_bridge_store_outside(b)
