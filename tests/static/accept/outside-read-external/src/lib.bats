#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload OU = "wasm.bats-packages.dev/bridge/src/outside.bats"
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"

(* The control of reject/outside-read-via-share-target: external_next_outside's
   file is read with the proof that its bytes are outside bytes *)
fn name_free (name: $R.option([k:nat] $DC.dblob(k))): void =
  case+ name of
  | ~$R.some(b) => $DC.blob_free(b)
  | ~$R.none() => ()

fn f (): void =
  $P.finish<$OU.external_outside>($OU.external_next_outside(), llam (found) =>
    case+ found of
    | ~$OU.ExternalOutside(file, name) => let
        val n = $OU.file_size_outside(file)
      in
        if n > 0 then (if n <= 1048576 then let
            val out = $A.alloc<byte>(n)
            val @(pfo, pfc, pflent | ba) = $OU.file_read_outside(file, 0, out, n)
            val back = $A.barr_to_arrx(pflent | ba)
            val () = $A.free<byte>(back)
            val () = $OU.file_close_outside(file)
          in name_free(name) end
          else let val () = $OU.file_close_outside(file) in name_free(name) end)
        else let val () = $OU.file_close_outside(file) in name_free(name) end
      end
    | ~$OU.ExternalStatusOutside(_, name) => name_free(name)
    | ~$OU.ExternalRejectedOutside(text, name) => let val () = name_free(text) in name_free(name) end
    | ~$OU.ExternalThrownOutside(text, name) => let val () = name_free(text) in name_free(name) end
    | ~$OU.ExternalUnexpectedOutside(_, text, name) => let val () = name_free(text) in name_free(name) end)
