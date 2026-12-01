#target wasm binary
#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"
staload OU = "wasm.bats-packages.dev/bridge/src/outside.bats"
staload WI = "wasm.bats-packages.dev/bridge/src/window.bats"

(* Asks for the files handed to the app with external_next_outside, one after
   another, and logs each: its name and constructor, then for a file whether it
   could be read (with the outside proof, file_read_outside), its size and its
   first byte, and for the others the status or the text JS kept *)

fn say {n:pos | n < 256} (line: string n): void = let
  val n = g1u2i(string1_length(line))
  val bytes = $A.alloc<byte>(n)
  val () = $A.write_text(bytes, 0, $A.text_lit(line), n)
  val @(frozen, borrowed) = $A.freeze<byte>(bytes)
  val () = $WI.log($WI.Info(), borrowed, n)
  val () = $A.drop<byte>(frozen, borrowed)
in $A.free<byte>($A.thaw<byte>(frozen)) end

(* Logs a name or a text JS kept, read from its blob, and frees it *)
fn say_kept (kept: $R.option([k:nat] $DC.dblob(k))): void =
  case+ kept of
  | ~$R.none() => say("(none)")
  | ~$R.some(blob) => let
      val k = $DC.blob_len(blob)
    in
      if k > 0 then (if k <= 4096 then let
        val bytes = $A.alloc<byte>(k)
        val () = $DC.blob_read(blob, 0, bytes, k)
        val () = $DC.blob_free(blob)
        val @(frozen, borrowed) = $A.freeze<byte>(bytes)
        val () = $WI.log($WI.Info(), borrowed, k)
        val () = $A.drop<byte>(frozen, borrowed)
      in $A.free<byte>($A.thaw<byte>(frozen)) end
      else let val () = say("(long)") in $DC.blob_free(blob) end)
      else let val () = say("(empty)") in $DC.blob_free(blob) end
    end

(* The file's bytes with the proof that they are outside bytes, its first
   byte read through the proved cells *)
fn read {n:pos | n <= 1048576} (f: !$OU.infile_outside(n), n: int n): void = let
  val a = $A.alloc<byte>(n)
  val @(pfo, pfc, pflent | ba) = $OU.file_read_outside(f, 0, a, n)
  val @(fz, cb) = $A.barr_freeze(ba)
  val @(pfn | first) = $A.cborrow_get(cb, 0)
  val () = $A.cborrow_drop(fz, cb)
  val back = $A.barr_to_arrx(pflent | $A.barr_thaw(fz))
  val () = $A.free<byte>(back)
  val () = (if n = 3 then say("read, 3 bytes") else say("read"))
in
  if first = 1 then say("first byte 1")
  else if first = 4 then say("first byte 4")
  else if first = 7 then say("first byte 7")
  else say("first byte other")
end

fun next {left:nat} .<left>. (left: int left): void =
  if left <= 0 then ()
  else $P.finish<$OU.external_outside>($OU.external_next_outside(), llam (found) => let
    val () = (case+ found of
      | ~$OU.ExternalOutside(f, name) => let
          val () = say_kept(name)
          val n = $OU.file_size_outside(f)
        in
          if n > 0 then (if n <= 1048576 then let
              val () = read(f, n)
            in $OU.file_close_outside(f) end
            else let val () = say("read") in $OU.file_close_outside(f) end)
          else let val () = say("read, empty") in $OU.file_close_outside(f) end
        end
      | ~$OU.ExternalStatusOutside(status, name) => let
          val () = say_kept(name)
        in if status = 404 then say("status 404") else say("status other") end
      | ~$OU.ExternalRejectedOutside(text, name) => let
          val () = say_kept(name)
          val () = say("rejected")
        in say_kept(text) end
      | ~$OU.ExternalThrownOutside(text, name) => let
          val () = say_kept(name)
          val () = say("thrown")
        in say_kept(text) end
      | ~$OU.ExternalUnexpectedOutside(code, text, name) => let
          val () = say_kept(name)
          val () = (if code = 9 then say("unexpected code 9")
                    else if code = 4242 then say("unexpected handle 4242")
                    else say("unexpected other code"))
        in say_kept(text) end)
  in next(left - 1) end)

implement main0 () = next(6)
