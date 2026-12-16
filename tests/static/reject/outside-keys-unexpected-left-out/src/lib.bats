#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload OK = "wasm.bats-packages.dev/bridge/src/outside_keys.bats"
staload IDB = "wasm.bats-packages.dev/bridge/src/idb.bats"
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"

fn free_text (t: $R.option([k:nat] $DC.dblob(k))): void =
  case+ t of ~$R.some(b) => $DC.blob_free(b) | ~$R.none() => ()

(* A listing with the answer JS never gives left out: the app would not say
   that the keys came back as something it cannot use *)
fn f (a: $OK.outside_keys_answer): void =
  case+ a of
  | ~$OK.OutsideKeysFound(keys) => $DC.blob_free(keys)
  | ~$OK.OutsideKeysAbsent() => ()
  | ~$OK.OutsideKeysEmpty() => ()
  | ~$OK.OutsideKeysNoDatabase(r) => $IDB.browser_reason_free(r)
  | ~$OK.OutsideKeysReadFailed(r) => $IDB.browser_reason_free(r)
  | ~$OK.OutsideKeysUnfit(t) => free_text(t)

fn g (): void =
  $P.finish<$OK.outside_keys_answer>($OK.file_idb_list_keys_outside(), llam (a) => f(a))
