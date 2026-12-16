#include "share/atspre_staload.hats"
#use array as A
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload OK = "wasm.bats-packages.dev/bridge/src/outside_keys.bats"
staload IDB = "wasm.bats-packages.dev/bridge/src/idb.bats"
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"

(* A key that has no u16 length let go with its text: the blob it keeps would
   leak *)
fn f (a: $OK.outside_keys_answer): void =
  case+ a of
  | ~$OK.OutsideKeysFound(keys) => $DC.blob_free(keys)
  | ~$OK.OutsideKeysAbsent() => ()
  | ~$OK.OutsideKeysEmpty() => ()
  | ~$OK.OutsideKeysNoDatabase(r) => $IDB.browser_reason_free(r)
  | ~$OK.OutsideKeysReadFailed(r) => $IDB.browser_reason_free(r)
  | ~$OK.OutsideKeysUnfit(_) => ()
  | ~$OK.OutsideKeysUnexpected(_, _) => ()
