#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The store file form emits more than the outside answer form: a builder with
   only the room of that form (147349 bytes) is not enough for it *)
fn f {n:nat | n + 147349 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= 153979] $BU.builder(m)): void =
  $B.produce_bridge_store_file(b)
