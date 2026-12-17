#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The package-info form emits more than the storage estimate form: a builder
   with only the room of that form (177274 bytes) is not enough for it *)
fn f {n:nat | n + 177274 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 179787] $BU.builder(m)): void =
  $B.produce_bridge_package_info(b)
