#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The storage estimate form emits more than the outside keys form: a builder
   with only the room of that form (174081 bytes) is not enough for it *)
fn f {n:nat | n + 174081 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 175874] $BU.builder(m)): void =
  $B.produce_bridge_storage_estimate(b)
