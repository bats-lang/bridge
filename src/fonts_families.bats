(* fonts_families -- which faces a font load finished (bridge#324, for quire#1450)

   The page's FontFaceSet fires `loadingdone` when some faces it was loading
   are done, and the event's `fontfaces` lists them: each FontFace has a
   `family` and a `status` (MDN: FontFaceSetLoadEvent, FontFace). The old
   atom, listen_fonts_loaded (media.bats), says only where the set stands
   (document.fonts.status) and names no face, so an app cannot tell a load of
   a face it lays text out in from one it does not. This atom is beside it
   and writes each face down; what to do with a family is the app's.

   What JS writes down (it decides nothing): one call of the listener for
   each face of each event, with a code byte and bytes.
     1 loaded  2 error  3 loading  4 unloaded  (FontFace.status as the
       platform documents it), then the face's family as UTF-8
     5 a status the platform does not document: the status as text, its
       length (int32 LE) before it, then the family
     6 the event has no `fontfaces` (undefined): nothing more
     7 reading the faces threw: the error's name as UTF-8
     8 the event lists no face: nothing more
   Bats decodes the code once, with case+, into a constructor of its own: no
   outcome is folded into another, and what is not one of these is
   FaceUnexpected with the bytes JS wrote. *)

#include "share/atspre_staload.hats"
staload "./event.bats"
staload "./decompress.bats"

#use array as A
#use arith as AR
#use result as R

(* ============================================================
   Public API
   ============================================================ *)

(* What the app is told, once for each face. Linear (the bytes JS wrote), so
   the consumer takes it apart with case+ ~ and frees every blob. In the
   blob of FaceLoaded, FaceError, FaceLoading and FaceUnloaded byte 0 is the
   code and the family is the bytes after it (face_family_len and
   face_family_read); FaceStatusUnexpected holds the status text's length k:
   the status is bytes [5, 5 + k) and the family the bytes after it
   (face_status_read, face_family_after_len, face_family_after_read);
   FacesUnreadable keeps the error's name from byte 1; FaceUnexpected the
   code and the bytes as they were. *)
#pub datavtype font_face =
  | FaceLoaded of ([n:pos] dblob(n))
  | FaceError of ([n:pos] dblob(n))
  | FaceLoading of ([n:pos] dblob(n))
  | FaceUnloaded of ([n:pos] dblob(n))
  | {k:nat}{n:pos | k + 5 <= n} FaceStatusUnexpected of (int k, dblob(n))
  | FacesNone  (* the event has no fontfaces *)
  | FacesUnreadable of ([n:pos] dblob(n))  (* reading them threw *)
  | FacesEmpty  (* the event lists no face *)
  | FacesNothing  (* JS gave no bytes at all: no code to read *)
  | FaceUnexpected of (int, [n:pos] dblob(n))  (* a code JS never gives (not 1 to 8), as it was *)

(* The bytes after the code of a blob *)
#pub fun face_family_len {n:pos} (b: !dblob(n)): int(n-1)

(* out[0, len) := the blob's bytes [1, 1 + len) *)
#pub fun face_family_read
  {n:pos}{k:nat | k + 1 <= n}{l:agz}{ow:addr}{m:pos | k <= m}
  (b: !dblob(n), out: !$A.arrx(byte, l, m, ow), len: int k): void

(* out[0, len) := the blob's bytes [5, 5 + len): the status text of a
   FaceStatusUnexpected whose status is k bytes *)
#pub fun face_status_read
  {n:pos}{k:nat | k + 5 <= n}{l:agz}{ow:addr}{m:pos | k <= m}
  (b: !dblob(n), out: !$A.arrx(byte, l, m, ow), len: int k): void

(* The family's length of a FaceStatusUnexpected, and out[0, len) := its bytes *)
#pub fun face_family_after_len
  {n:pos}{k:nat | k + 5 <= n} (b: !dblob(n), status_len: int k): int(n - 5 - k)

#pub fun face_family_after_read
  {n:pos}{k:nat | k + 5 <= n}{j:nat | k + 5 + j <= n}{l:agz}{ow:addr}{m:pos | j <= m}
  (b: !dblob(n), status_len: int k, out: !$A.arrx(byte, l, m, ow), len: int j): void

(* Whether the faces of a load are reported: false where the page has no
   document.fonts *)
#pub fun fonts_families_available(): bool

(* A listener for the faces whose load ended, called once for each face of
   each loadingdone, with what JS wrote. One listener at a time: a later
   call replaces the earlier one's callback in the slot. *)
#pub fun listen_fonts_loaded_families
  (listener_id: listener_id,
   callback: (font_face) -<lincloptr1> void): void

(* ============================================================
   WASM implementation
   ============================================================ *)

#target wasm begin

implement face_family_len{n}(b) = blob_len(b) - 1

implement face_family_read{n}{k}{l}{ow}{m}(b, out, len) =
  blob_read(b, 1, out, len)

implement face_status_read{n}{k}{l}{ow}{m}(b, out, len) =
  blob_read(b, 5, out, len)

implement face_family_after_len{n}{k}(b, status_len) = blob_len(b) - 5 - status_len

implement face_family_after_read{n}{k}{j}{l}{ow}{m}(b, status_len, out, len) =
  blob_read(b, 5 + status_len, out, len)

(* The code byte of a blob *)
fn _code {n:pos} (b: !dblob(n)): int = let
  val one = $A.alloc<byte>(1)
  val () = blob_read(b, 0, one, 1)
  val c = byte2int0($A.get<byte>(one, 0))
  val () = $A.free<byte>(one)
in c end

(* The int32 LE at b[1, 5) as a length of the status text that fits the blob: -1 when JS's word is
   past 2^31 or longer than the bytes that follow it. The type holds the range, so the case below
   needs no cast and no check of its own (array's barr_get_be32 gives each byte below 256) *)
fn _status_length {n:nat | n >= 5} (b: !dblob(n)): [k:int | ~1 <= k; k + 5 <= n] int k = let
  val cell = $A.alloc<byte>(4)
  val () = blob_read(b, 1, cell, 4)
  val @(proved | cells) = $A.barr_of_arr(cell)
  val (_, _, _, _ | @(e0, e1, e2, e3)) = $A.barr_get_be32(cells, 0)
  val () = $A.barr_free(cells)
  val room = $AR.sub_g1(blob_len(b), 5)
in
  if $AR.lt_g1(e3, 128) then let
    val low = $AR.add_g1(e0, $AR.mul_g1(e1, 256))
    val mid = $AR.add_g1(low, $AR.mul_g1(e2, 65536))
    val whole = $AR.add_g1(mid, $AR.mul_g1(e3, 16777216))
  in
    if $AR.gt_g1(whole, room) then ~1 else whole
  end
  else ~1
end

(* Code 5: the length of the status text, within the blob by its type *)
fn _unknown_status {n:pos} (blob: dblob(n)): font_face =
  if blob_len(blob) < 5 then FaceUnexpected(5, blob)
  else let
    val k = _status_length(blob)
  in
    if $AR.lt_g1(k, 0) then FaceUnexpected(5, blob)
    else FaceStatusUnexpected(k, blob)
  end

fn _decoded (payload: event_payload): font_face =
  case+ event_take(payload) of
  | ~$R.none() => FacesNothing()
  | ~$R.some(blob) => let
      val n = blob_len(blob)
    in
      if n <= 0 then let val () = blob_free(blob) in FacesNothing() end
      else let
        val code = _code(blob)
      in
        if code = 1 then FaceLoaded(blob)
        else if code = 2 then FaceError(blob)
        else if code = 3 then FaceLoading(blob)
        else if code = 4 then FaceUnloaded(blob)
        else if code = 5 then _unknown_status(blob)
        else if code = 6 then let val () = blob_free(blob) in FacesNone() end
        else if code = 7 then FacesUnreadable(blob)
        else if code = 8 then let val () = blob_free(blob) in FacesEmpty() end
        else FaceUnexpected(code, blob)
      end
    end

$UNSAFE begin
%{
extern void bats_listener_set_decoded(int id, void *decoder, void *inner);
extern int bats_js_fonts_families_available(void);
extern void bats_js_listen_fonts_families(int);
%}
extern fun _bats_js_fonts_families_available
  (): int = "mac#bats_js_fonts_families_available"
extern fun _bats_js_listen_fonts_families
  (listener_id: int): void = "mac#bats_js_listen_fonts_families"
end

implement fonts_families_available() = _bats_js_fonts_families_available() > 0

(* The slot holds the decoder and the callback, and frees both (the
   decoder holds only the callback's pointer). *)
implement listen_fonts_loaded_families(listener_id, callback) = let
  val inner = $UNSAFE begin $UNSAFE.castvwtp0{ptr}(callback) end
  val decode = llam (payload: event_payload): int =<lincloptr1> let
      val face = _decoded(payload)
      val call = $UNSAFE begin $UNSAFE.cast{(font_face) -<cloref1> void}(inner) end
      val () = call(face)
    in 0 end
  val decoder = $UNSAFE begin $UNSAFE.castvwtp0{ptr}(decode) end
  val () = $UNSAFE begin
    $extfcall(void, "bats_listener_set_decoded", listener_id, decoder, inner) end
in _bats_js_listen_fonts_families(listener_id) end

end (* #target wasm *)
