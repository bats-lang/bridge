#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The ATTACH_SHADOW form emits more than the package-info form: a builder
   with only the room of that form (179787 bytes) is not enough for it *)
fn f {n:nat | n + 179787 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 181087] $BU.builder(m)): void =
  $B.produce_bridge_attach_shadow(b)
