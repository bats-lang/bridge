#target wasm binary
#include "share/atspre_staload.hats"
#use array as A
#use wasm.bats-packages.dev/bridge as B
staload NAV = "wasm.bats-packages.dev/bridge/src/nav.bats"
staload FF = "wasm.bats-packages.dev/bridge/src/fonts_families.bats"
staload BD = "wasm.bats-packages.dev/bridge/src/decompress.bats"

(* a[0, n) pushed as the page's address, which check.mjs prints *)
fn push_bytes {l:agz}{n:nat} (a: $A.arr(byte, l, n), n: int n): void = let
  val @(frozen, borrowed) = $A.freeze<byte>(a)
  val () = $NAV.push_state(borrowed, n)
  val () = $A.drop<byte>(frozen, borrowed)
in $A.free<byte>($A.thaw<byte>(frozen)) end

fn push_text {n:pos | n < 256} (s: string n): void = let
  val n = g1u2i(string1_length(s))
  val a = $A.alloc<byte>(n)
  val () = $A.write_text(a, 0, $A.text_lit(s), n)
in push_bytes(a, n) end

(* The bytes after the code of a blob, pushed (at most 200) *)
fn push_family {n:pos} (blob: !$BD.dblob(n)): void = let
  val k = $FF.face_family_len(blob)
in
  if k <= 0 then push_text("(none)")
  else if k > 200 then push_text("(long)")
  else let
    val copy = $A.alloc<byte>(k)
    val () = $FF.face_family_read(blob, copy, k)
  in push_bytes(copy, k) end
end

(* A FaceStatusUnexpected's status text and then its family *)
fn push_status_and_family {n:pos}{k:nat | k + 5 <= n} (blob: !$BD.dblob(n), k: int k): void = let
  val () = (if k <= 0 then push_text("(none)")
    else if k > 200 then push_text("(long)")
    else let
      val copy = $A.alloc<byte>(k)
      val () = $FF.face_status_read(blob, copy, k)
    in push_bytes(copy, k) end)
  val j = $FF.face_family_after_len(blob, k)
in
  if j <= 0 then push_text("(none)")
  else if j > 200 then push_text("(long)")
  else let
    val copy = $A.alloc<byte>(j)
    val () = $FF.face_family_after_read(blob, k, copy, j)
  in push_bytes(copy, j) end
end

(* Each face of each loadingdone, every constructor visibly: what it is, then
   its text; check.mjs prints each push *)
fn listen (): void =
  $FF.listen_fonts_loaded_families(0, llam(face) =>
    case+ face of
    | ~$FF.FaceLoaded(blob) => let
        val () = push_text("loaded")
        val () = push_family(blob)
      in $BD.blob_free(blob) end
    | ~$FF.FaceError(blob) => let
        val () = push_text("error")
        val () = push_family(blob)
      in $BD.blob_free(blob) end
    | ~$FF.FaceLoading(blob) => let
        val () = push_text("loading")
        val () = push_family(blob)
      in $BD.blob_free(blob) end
    | ~$FF.FaceUnloaded(blob) => let
        val () = push_text("unloaded")
        val () = push_family(blob)
      in $BD.blob_free(blob) end
    | ~$FF.FaceStatusUnexpected(k, blob) => let
        val () = push_text("unexpected status")
        val () = push_status_and_family(blob, k)
      in $BD.blob_free(blob) end
    | ~$FF.FacesNone() => push_text("no fontfaces")
    | ~$FF.FacesUnreadable(blob) => let
        val () = push_text("unreadable")
        val () = push_family(blob)
      in $BD.blob_free(blob) end
    | ~$FF.FacesEmpty() => push_text("no face")
    | ~$FF.FacesNothing() => push_text("nothing")
    | ~$FF.FaceUnexpected(code, blob) => let
        val () = (if code = 9 then push_text("unexpected code 9")
          else if code = 5 then push_text("unexpected code 5")
          else push_text("unexpected other code"))
        val () = push_family(blob)
      in $BD.blob_free(blob) end)

implement main0 () = let
  val () = (if $FF.fonts_families_available() then push_text("available") else push_text("unavailable"))
in listen() end
