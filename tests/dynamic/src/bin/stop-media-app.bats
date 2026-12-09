#target wasm binary
#include "share/atspre_staload.hats"
#use array as A
#use wasm.bats-packages.dev/bridge as B
staload DM = "wasm.bats-packages.dev/bridge/src/dom.bats"
staload EV = "wasm.bats-packages.dev/bridge/src/event.bats"

#define CAP 256

(* s at off as the stream writes a name: its length (u16, little
   endian), then its bytes; the offset after it *)
fn put_name {l:agz}{o:nat}{n:pos | n < 256; o + 2 + n <= CAP}
  (buf: !$A.arr(byte, l, CAP), off: int o, s: string n): int(o + 2 + n) = let
  val n = g1u2i(string1_length(s))
  val () = $A.set<byte>(buf, off, $A.int2byte(n))
  val () = $A.set<byte>(buf, off + 1, $A.int2byte(0))
  val () = $A.write_text(buf, off + 2, $A.text_lit(s), n)
in off + 2 + n end

(* One byte at off; the offset after it *)
fn put_byte {l:agz}{o:nat | o + 1 <= CAP}{v:nat | v < 256}
  (buf: !$A.arr(byte, l, CAP), off: int o, v: int v): int(o + 1) = let
  val () = $A.set<byte>(buf, off, $A.int2byte(v))
in off + 1 end

(* CLONE_NODE: [8][id][source id][parent id]: "late", a copy of "page"
   in "sheet", made in the same task as what follows it, so its media
   have not yet started their resource selection *)
fn put_late {l:agz} (buf: !$A.arr(byte, l, CAP)): int(20) = let
  val off = put_byte(buf, 0, 8)
  val off = put_name(buf, off, "late")
  val off = put_name(buf, off, "page")
in put_name(buf, off, "sheet") end

(* STOP_MEDIA: [21][id] *)
fn put_stop {l:agz}{o:nat}{n:pos | n < 256; o + 3 + n <= CAP}
  (buf: !$A.arr(byte, l, CAP), off: int o, id: string n): int(o + 3 + n) = let
  val off = put_byte(buf, off, 21)
in put_name(buf, off, id) end

(* SET_ATTR: [2][id][u8 name length][name][u16 value length][value]: src
   set to "data:," (the stop that existed before STOP_MEDIA, which an
   element reaches only by its id) *)
fn put_empty_src {l:agz}{o:nat}{n:pos | n < 256; o + 15 + n <= CAP}
  (buf: !$A.arr(byte, l, CAP), off: int o, id: string n): int(o + 15 + n) = let
  val off = put_byte(buf, off, 2)
  val off = put_name(buf, off, id)
  val off = put_byte(buf, off, 3)
  val () = $A.write_text(buf, off, $A.text_lit("src"), 3)
  val off = off + 3
in put_name(buf, off, "data:,") end

(* check.mjs made element "page" (an audio "voice" with a blob URL as its
   src, a video "film" whose blob URL is in a source child). In one
   flush, "page" is cloned into "sheet" as "copy". A click on "stop"
   then, in one flush, clones "page" again as "late" and stops the
   media at and under "page", "copy" and "late" (STOP_MEDIA); a click
   on "old" clones "late" the same way and then sets the src of "voice"
   and "film", the only media with ids, to "data:,". check.mjs revokes
   the blob URLs right after the click, in the same task *)
implement main0 () = let
  val buf = $A.alloc<byte>(CAP)
  val off = put_byte(buf, 0, 8)
  val off = put_name(buf, off, "copy")
  val off = put_name(buf, off, "page")
  val off = put_name(buf, off, "sheet")
  val () = $DM.dom_flush(buf, off)
  val () = $A.free<byte>(buf)
  val stop = $A.alloc<byte>(4)
  val () = $A.write_text(stop, 0, $A.text_lit("stop"), 4)
  val old = $A.alloc<byte>(3)
  val () = $A.write_text(old, 0, $A.text_lit("old"), 3)
  val click = $A.alloc<byte>(5)
  val () = $A.write_text(click, 0, $A.text_lit("click"), 5)
  val @(stop_frozen, stop_id) = $A.freeze<byte>(stop)
  val @(old_frozen, old_id) = $A.freeze<byte>(old)
  val @(click_frozen, click_type) = $A.freeze<byte>(click)
  val () = $EV.listen(stop_id, 4, click_type, 5, 0, llam (payload) => let
    val buf = $A.alloc<byte>(CAP)
    val off = put_late(buf)
    val off = put_stop(buf, off, "page")
    val off = put_stop(buf, off, "copy")
    val off = put_stop(buf, off, "late")
    val () = $DM.dom_flush(buf, off)
    val () = $A.free<byte>(buf)
  in 0 end)
  val () = $EV.listen(old_id, 3, click_type, 5, 1, llam (payload) => let
    val buf = $A.alloc<byte>(CAP)
    val off = put_late(buf)
    val off = put_empty_src(buf, off, "voice")
    val off = put_empty_src(buf, off, "film")
    val () = $DM.dom_flush(buf, off)
    val () = $A.free<byte>(buf)
  in 0 end)
  val () = $A.drop<byte>(stop_frozen, stop_id)
  val () = $A.free<byte>($A.thaw<byte>(stop_frozen))
  val () = $A.drop<byte>(old_frozen, old_id)
  val () = $A.free<byte>($A.thaw<byte>(old_frozen))
  val () = $A.drop<byte>(click_frozen, click_type)
in $A.free<byte>($A.thaw<byte>(click_frozen)) end
