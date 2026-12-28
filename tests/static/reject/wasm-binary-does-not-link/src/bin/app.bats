#target wasm binary
(* Only the link refuses it: bridge's C defines the symbol too (one defined nowhere is an import) *)
#include "share/atspre_staload.hats"
#use wasm.bats-packages.dev/bridge as B

#pub fn measure_set_again (slot: int, v: int): void = "ext#bats_measure_set"

implement measure_set_again (slot, v) = ()

implement main0 () = measure_set_again (0, 0)
