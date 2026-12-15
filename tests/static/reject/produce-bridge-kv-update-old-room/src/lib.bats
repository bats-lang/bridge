#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The kv update form emits more than the kv form: a builder with only the room
   of that form (164229 bytes) is not enough for it *)
fn f {n:nat | n + 164229 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= 167629] $BU.builder(m)): void =
  $B.produce_bridge_kv_update(b)
