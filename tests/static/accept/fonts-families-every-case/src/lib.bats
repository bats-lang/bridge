#include "share/atspre_staload.hats"
#use array as A
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.sats"
staload FF = "wasm.bats-packages.dev/bridge/src/fonts_families.sats"

(* A face taken apart in every case, each blob freed *)
fn taken (f: $FF.font_face): void =
  case+ f of
  | ~$FF.FaceLoaded(family) => $DC.blob_free(family)
  | ~$FF.FaceError(family) => $DC.blob_free(family)
  | ~$FF.FaceLoading(family) => $DC.blob_free(family)
  | ~$FF.FaceUnloaded(family) => $DC.blob_free(family)
  | ~$FF.FaceStatusUnexpected(_, bytes) => $DC.blob_free(bytes)
  | ~$FF.FacesNone() => ()
  | ~$FF.FacesUnreadable(name) => $DC.blob_free(name)
  | ~$FF.FacesEmpty() => ()
  | ~$FF.FacesNothing() => ()
  | ~$FF.FaceUnexpected(_, bytes) => $DC.blob_free(bytes)

(* The listener takes a linear closure made with llam, and the atom says
   whether it is there *)
fn f (): void = let
  val () = $FF.listen_fonts_loaded_families(0, llam(face) => taken(face))
in if $FF.fonts_families_available() then () else () end
