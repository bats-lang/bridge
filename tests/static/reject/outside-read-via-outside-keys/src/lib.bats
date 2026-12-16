#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload OU = "wasm.bats-packages.dev/bridge/src/outside.bats"
staload OK = "wasm.bats-packages.dev/bridge/src/outside_keys.bats"
staload IDB = "wasm.bats-packages.dev/bridge/src/idb.bats"
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"

(* The keys of bats-outside are names the program wrote, a plain blob: they
   are not outside bytes (bridge#341), so they have no OUTSIDE_READ *)
fn f (): void =
  $P.finish<$OK.outside_keys_answer>($OK.file_idb_list_keys_outside(), llam (got) =>
    case+ got of
    | ~$OK.OutsideKeysFound(keys) => let
        val k = $DC.blob_len(keys)
        val out = $A.alloc<byte>(k)
        val @(pfo, pfc, pflent | ba) = $OU.blob_read_outside(keys, out, k)
      in () end
    | ~$OK.OutsideKeysAbsent() => ()
    | ~$OK.OutsideKeysEmpty() => ()
    | ~$OK.OutsideKeysNoDatabase(r) => $IDB.browser_reason_free(r)
    | ~$OK.OutsideKeysReadFailed(r) => $IDB.browser_reason_free(r)
    | ~$OK.OutsideKeysUnfit(t) => (case+ t of ~$R.some(b) => $DC.blob_free(b) | ~$R.none() => ())
    | ~$OK.OutsideKeysUnexpected(_, _) => ())
