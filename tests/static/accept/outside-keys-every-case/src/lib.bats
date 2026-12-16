#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload OK = "wasm.bats-packages.dev/bridge/src/outside_keys.bats"
staload IDB = "wasm.bats-packages.dev/bridge/src/idb.bats"
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"

(* The keys of bats-outside (bridge#341): the listing matched with every
   constructor, the keys read as the ordinary blob they are *)
fn free_text (t: $R.option([k:nat] $DC.dblob(k))): void =
  case+ t of ~$R.some(b) => $DC.blob_free(b) | ~$R.none() => ()

fn first_length {k:nat} (keys: !$DC.dblob(k)): int = let
  val k = $DC.blob_len(keys)
in
  if k >= 2 then let
      val out = $A.alloc<byte>(2)
      val () = $DC.blob_read(keys, 0, out, 2)
      val low = byte2int0($A.get<byte>(out, 0))
      val high = byte2int0($A.get<byte>(out, 1))
      val () = $A.free<byte>(out)
    in low + 256 * high end
  else ~1
end

fn listed (a: $OK.outside_keys_answer): void =
  case+ a of
  | ~$OK.OutsideKeysFound(keys) => let
      val _ = first_length(keys)
    in $DC.blob_free(keys) end
  | ~$OK.OutsideKeysAbsent() => ()
  | ~$OK.OutsideKeysEmpty() => ()
  | ~$OK.OutsideKeysNoDatabase(r) => $IDB.browser_reason_free(r)
  | ~$OK.OutsideKeysReadFailed(r) => $IDB.browser_reason_free(r)
  | ~$OK.OutsideKeysUnfit(t) => free_text(t)
  | ~$OK.OutsideKeysUnexpected(_, _) => ()

fn list (): void =
  $P.finish<$OK.outside_keys_answer>($OK.file_idb_list_keys_outside(), llam (a) => listed(a))
