#include "share/atspre_staload.hats"
#use array as A
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.sats"
staload MP = "wasm.bats-packages.dev/bridge/src/media_play.sats"

(* A play let go with its id: the blob it keeps would leak *)
fn f (p: $MP.media_play): void =
  case+ p of
  | ~$MP.MediaPlayed(_, _) => ()
  | ~$MP.MediaPlayedNoId(_) => ()
  | ~$MP.MediaPlayNothing() => ()
  | ~$MP.MediaPlayNotMedia(name) => $DC.blob_free(name)
  | ~$MP.MediaPlayUnexpected(_, bytes) => $DC.blob_free(bytes)
