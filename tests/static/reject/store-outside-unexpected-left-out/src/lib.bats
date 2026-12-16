#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload OU = "wasm.bats-packages.dev/bridge/src/outside.bats"
staload SO = "wasm.bats-packages.dev/bridge/src/store_outside.bats"
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"

fn free_text (t: $R.option([k:nat] $DC.dblob(k))): void =
  case+ t of ~$R.some(b) => $DC.blob_free(b) | ~$R.none() => ()

(* A read back with the answer JS never gives left out: the app would not say
   that the outside copy came back as something it cannot use *)
fn f (a: $SO.store_read_outside_answer): void =
  case+ a of
  | ~$SO.StoreReadFoundOutside(file) => $OU.file_close_outside(file)
  | ~$SO.StoreReadNoneOutside() => ()
  | ~$SO.StoreReadNotHereOutside() => ()
  | ~$SO.StoreReadRejectedOutside(t) => free_text(t)
  | ~$SO.StoreReadThrownOutside(t) => free_text(t)

fn g {lk:agz}{nk:pos}(key: !$A.borrow(byte, lk, nk), nk: int nk): void =
  $P.finish<$SO.store_read_outside_answer>($SO.store_file_read_outside(key, nk), llam (a) => f(a))
