#target wasm binary
(* A wasm binary that uses bridge passes bats check: a dependent's check emits bridge's
   test blocks for wasm too, and they must not reach a native-only package (keyword: plugin-names, bridge#308) *)
#include "share/atspre_staload.hats"
#use wasm.bats-packages.dev/bridge as B

implement main0 () = ()
