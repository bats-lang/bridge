#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The form with PackageInfo writes a line more than the old form: a builder
   with only the old form's room (640 bytes) is not enough for it *)
fn f {n:nat | n + 640 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 737] $BU.builder(m)): void =
  $B.produce_plugin_dependencies_package_info(b, "    ")
