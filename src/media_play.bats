(* media_play -- a media element started to play (bridge#292, for quire#450)

   An <audio> or <video> fires `play` on itself when it starts (or resumes)
   playing, by its own controls or by a script. That event does not bubble, so
   listen_document (event.bats) never hears it, and a press on the native
   controls does not reach the page at all in some engines: bridge listens
   once in the capture phase on the document and passes the element's id to
   the app, which decides what to do (pause its narration, for quire). The
   same shape as image_error.bats (bridge#277).

   What JS writes down (it decides nothing): one code byte, then bytes.
     1 an <audio>, then its id as UTF-8     2 a <video>, then its id
     3 an <audio> with no id (nothing more) 4 a <video> with no id
     5 anything else that fired play, then its localName as UTF-8
       (empty for a target that is not an element)
   Bats decodes the code once, with case+, into a constructor of its own:
   no outcome is folded into another, and what is not one of these is
   MediaPlayUnexpected with the bytes JS wrote. *)

#include "share/atspre_staload.hats"
staload "./event.bats"
staload "./decompress.bats"

#use array as A
#use result as R

(* ============================================================
   Public API
   ============================================================ *)

#pub datatype media_kind =
  | MediaAudio
  | MediaVideo

(* What the app is told. Linear (the bytes JS wrote), so the consumer takes
   it apart with case+ ~ and frees every blob. In the blob of MediaPlayed and
   of MediaPlayUnexpected byte 0 is the code: the id is the bytes after it,
   read with media_id_len and media_id_read (the localName of
   MediaPlayNotMedia, the bytes of an unknown code: the same, from byte 1). *)
#pub datavtype media_play =
  | MediaPlayed of (media_kind, [n:pos | n >= 2] dblob(n))  (* an element with an id *)
  | MediaPlayedNoId of media_kind  (* an element with no id, not the app's *)
  | MediaPlayNothing  (* JS gave no bytes at all: no code to read *)
  | MediaPlayNotMedia of ([n:pos] dblob(n))  (* code 5: after the code, the target's localName *)
  | MediaPlayUnexpected of (int, [n:pos] dblob(n))  (* a code JS never gives (not 1 to 5), as it was *)

(* The bytes after the code of a blob *)
#pub fun media_id_len {n:pos} (b: !dblob(n)): int(n-1)

(* out[0, len) := the blob's bytes [1, 1 + len) *)
#pub fun media_id_read
  {n:pos}{k:nat | k + 1 <= n}{l:agz}{ow:addr}{m:pos | k <= m}
  (b: !dblob(n), out: !$A.arrx(byte, l, m, ow), len: int k): void

(* Whether play events are reported: false where the page has no document
   to listen on *)
#pub fun media_play_available(): bool

(* A listener for the media elements that start to play, called once for
   each play event, with what JS wrote. One listener at a time: a later
   call replaces the earlier one's callback in the slot. *)
#pub fun listen_media_play
  (listener_id: listener_id,
   callback: (media_play) -<lincloptr1> void): void

(* ============================================================
   Implementation
   ============================================================ *)

(* ============================================================
   WASM implementation
   ============================================================ *)

#target wasm begin

implement media_id_len{n}(b) = blob_len(b) - 1

implement media_id_read{n}{k}{l}{ow}{m}(b, out, len) =
  blob_read(b, 1, out, len)

(* The code byte of a blob *)
fn _code {n:pos} (b: !dblob(n)): int = let
  val one = $A.alloc<byte>(1)
  val () = blob_read(b, 0, one, 1)
  val c = byte2int0($A.get<byte>(one, 0))
  val () = $A.free<byte>(one)
in c end

fn _decoded (payload: event_payload): media_play =
  case+ event_take(payload) of
  | ~$R.none() => MediaPlayNothing()
  | ~$R.some(blob) => let
      val n = blob_len(blob)
    in
      if n <= 0 then let val () = blob_free(blob) in MediaPlayNothing() end
      else let
        val code = _code(blob)
      in
        if code = 1 then (if n >= 2 then MediaPlayed(MediaAudio(), blob)
          else let val () = blob_free(blob) in MediaPlayedNoId(MediaAudio()) end)
        else if code = 2 then (if n >= 2 then MediaPlayed(MediaVideo(), blob)
          else let val () = blob_free(blob) in MediaPlayedNoId(MediaVideo()) end)
        else if code = 3 then let val () = blob_free(blob) in MediaPlayedNoId(MediaAudio()) end
        else if code = 4 then let val () = blob_free(blob) in MediaPlayedNoId(MediaVideo()) end
        else if code = 5 then MediaPlayNotMedia(blob)
        else MediaPlayUnexpected(code, blob)
      end
    end


$UNSAFE begin
%{
extern void bats_listener_set_decoded(int id, void *decoder, void *inner);
extern int bats_js_media_play_available(void);
extern void bats_js_listen_media_play(int);
%}
extern fun _bats_js_media_play_available
  (): int = "mac#bats_js_media_play_available"
extern fun _bats_js_listen_media_play
  (listener_id: int): void = "mac#bats_js_listen_media_play"
end

implement media_play_available() = _bats_js_media_play_available() > 0

(* The slot holds the decoder and the callback, and frees both (the
   decoder holds only the callback's pointer). *)
implement listen_media_play(listener_id, callback) = let
  val inner = $UNSAFE begin $UNSAFE.castvwtp0{ptr}(callback) end
  val decode = llam (payload: event_payload): int =<lincloptr1> let
      val played = _decoded(payload)
      val call = $UNSAFE begin $UNSAFE.cast{(media_play) -<cloref1> void}(inner) end
      val () = call(played)
    in 0 end
  val decoder = $UNSAFE begin $UNSAFE.castvwtp0{ptr}(decode) end
  val () = $UNSAFE begin
    $extfcall(void, "bats_listener_set_decoded", listener_id, decoder, inner) end
in _bats_js_listen_media_play(listener_id) end

end (* #target wasm *)
