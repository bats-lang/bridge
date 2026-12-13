#include "share/atspre_staload.hats"
#use array as A
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.sats"
staload FF = "wasm.bats-packages.dev/bridge/src/fonts_families.sats"

(* A face let go with its family: the blob it keeps would leak *)
fn f (face: $FF.font_face): void =
  case+ face of
  | ~$FF.FaceLoaded(_) => ()
  | ~$FF.FaceError(family) => $DC.blob_free(family)
  | ~$FF.FaceLoading(family) => $DC.blob_free(family)
  | ~$FF.FaceUnloaded(family) => $DC.blob_free(family)
  | ~$FF.FaceStatusUnexpected(_, bytes) => $DC.blob_free(bytes)
  | ~$FF.FacesNone() => ()
  | ~$FF.FacesUnreadable(name) => $DC.blob_free(name)
  | ~$FF.FacesEmpty() => ()
  | ~$FF.FacesNothing() => ()
  | ~$FF.FaceUnexpected(_, bytes) => $DC.blob_free(bytes)
