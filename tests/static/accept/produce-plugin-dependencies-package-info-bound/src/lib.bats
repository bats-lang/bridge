#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The plugins' package.json lines: the old form keeps its bound of 640 bytes
   (the table without PackageInfo), and the form with PackageInfo has 737
   (keyword: plugin-overlap, bridge#344) *)
fn old_form {n:nat | n + 640 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 640] $BU.builder(m)): void =
  $B.produce_plugin_dependencies(b, "    ")

fn package_info_form {n:nat | n + 737 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 737] $BU.builder(m)): void =
  $B.produce_plugin_dependencies_package_info(b, "    ")
