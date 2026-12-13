#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The kv form emits more than the store file form: a builder with only the
   room of that form (153979 bytes) is not enough for it *)
fn f {n:nat | n + 153979 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= 156279] $BU.builder(m)): void =
  $B.produce_bridge_kv(b)
