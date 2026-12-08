#target wasm binary
#include "share/atspre_staload.hats"
#use array as A
#use wasm.bats-packages.dev/bridge as B
staload BD = "wasm.bats-packages.dev/bridge/src/decompress.bats"
staload MP = "wasm.bats-packages.dev/bridge/src/media_play.bats"
staload NAV = "wasm.bats-packages.dev/bridge/src/nav.bats"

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
fn push_rest {n:pos} (blob: !$BD.dblob(n)): void = let
  val k = $MP.media_id_len(blob)
in
  if k <= 0 then push_text("(none)")
  else if k > 200 then push_text("(long)")
  else let
    val copy = $A.alloc<byte>(k)
    val () = $MP.media_id_read(blob, copy, k)
  in push_bytes(copy, k) end
end

fn kind_text (k: $MP.media_kind): void =
  case+ k of
  | $MP.MediaAudio() => push_text("audio")
  | $MP.MediaVideo() => push_text("video")

(* Each play event, every constructor visibly: the kind and the id, then
   check.mjs prints each push *)
fn listen (): void =
  $MP.listen_media_play(0, llam(played) =>
    case+ played of
    | ~$MP.MediaPlayed(kind, blob) => let
        val () = kind_text(kind)
        val () = push_rest(blob)
      in $BD.blob_free(blob) end
    | ~$MP.MediaPlayedNoId(kind) => let
        val () = push_text("no id")
      in kind_text(kind) end
    | ~$MP.MediaPlayNothing() => push_text("nothing")
    | ~$MP.MediaPlayNotMedia(blob) => let
        val () = push_text("not media")
        val () = push_rest(blob)
      in $BD.blob_free(blob) end
    | ~$MP.MediaPlayUnexpected(code, blob) => let
        val () = (if code = 9 then push_text("unexpected code 9") else push_text("unexpected other code"))
        val () = push_rest(blob)
      in $BD.blob_free(blob) end)

implement main0 () = let
  val () = (if $MP.media_play_available() then push_text("available") else push_text("unavailable"))
in listen() end
