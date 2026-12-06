#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload OU = "wasm.bats-packages.dev/bridge/src/outside.bats"
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"
staload BF = "wasm.bats-packages.dev/bridge/src/file.bats"
staload EX = "wasm.bats-packages.dev/bridge/src/external.bats"

(* external_next's file (launchQueue, the share target, a URL the program
   fetches) is an infile, not an infile_outside: only external_next_outside
   gives outside bytes (accept/outside-read-external is the same program on it) *)
fn name_free (name: $R.option([k:nat] $DC.dblob(k))): void =
  case+ name of
  | ~$R.some(b) => $DC.blob_free(b)
  | ~$R.none() => ()

fn f (): void =
  $P.finish<$EX.external>($EX.external_next(), llam (found) =>
    case+ found of
    | ~$EX.External(file, name) => let
        val n = $BF.file_size(file)
      in
        if n > 0 then (if n <= 1048576 then let
            val out = $A.alloc<byte>(n)
            val @(pfo, pfc, pflent | ba) = $OU.file_read_outside(file, 0, out, n)
            val back = $A.barr_to_arrx(pflent | ba)
            val () = $A.free<byte>(back)
            val () = $BF.file_close(file)
          in name_free(name) end
          else let val () = $BF.file_close(file) in name_free(name) end)
        else let val () = $BF.file_close(file) in name_free(name) end
      end
    | ~$EX.ExternalUnreadable(name) => name_free(name))
