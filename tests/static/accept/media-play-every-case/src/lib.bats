#include "share/atspre_staload.hats"
#use array as A
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.sats"
staload MP = "wasm.bats-packages.dev/bridge/src/media_play.sats"

(* A play taken apart in every case, each blob freed *)
fn played (p: $MP.media_play): void =
  case+ p of
  | ~$MP.MediaPlayed(_, id) => $DC.blob_free(id)
  | ~$MP.MediaPlayedNoId(_) => ()
  | ~$MP.MediaPlayNothing() => ()
  | ~$MP.MediaPlayNotMedia(name) => $DC.blob_free(name)
  | ~$MP.MediaPlayUnexpected(_, bytes) => $DC.blob_free(bytes)

(* The listener takes a linear closure made with llam, and the atom says
   whether it is there *)
fn f (): void = let
  val () = $MP.listen_media_play(0, llam(p) => played(p))
in if $MP.media_play_available() then () else () end
