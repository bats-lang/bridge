#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload OU = "wasm.bats-packages.dev/bridge/src/outside.bats"
staload SF = "wasm.bats-packages.dev/bridge/src/store_file.bats"
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"

(* A store file (store_file_read, kv's backend in the app) is a plain blob: the
   program wrote it, so only store_file_read_outside gives outside bytes back
   from the app's files (bridge#339) *)
fn f {lk:agz}{nk:pos}(key: !$A.borrow(byte, lk, nk), nk: int nk): void =
  $P.finish<$SF.store_read_answer>($SF.store_file_read(key, nk), llam (got) =>
    case+ got of
    | ~$SF.StoreReadFound(blob) => let
        val k = $DC.blob_len(blob)
        val out = $A.alloc<byte>(k)
        val @(pfo, pfc, pflent | ba) = $OU.blob_read_outside(blob, out, k)
      in () end
    | ~$SF.StoreReadNone() => ()
    | ~$SF.StoreReadNotHere() => ()
    | ~$SF.StoreReadEmpty() => ()
    | ~$SF.StoreReadRejected(t) => ()
    | ~$SF.StoreReadThrown(t) => ()
    | ~$SF.StoreReadUnexpected(_) => ())
