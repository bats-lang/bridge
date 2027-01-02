#target wasm binary
#include "share/atspre_staload.hats"
#use array as A
#use wasm.bats-packages.dev/bridge as B
staload DM = "wasm.bats-packages.dev/bridge/src/dom.bats"

#define CAP 1024

(* s at off as the stream writes a name: its length (u16, little
   endian), then its bytes; the offset after it *)
fn put_name {l:agz}{o:nat}{n:pos | n < 256; o + 2 + n <= CAP}
  (buf: !$A.arr(byte, l, CAP), off: int o, s: string n): int(o + 2 + n) = let
  val n = g1u2i(string1_length(s))
  val () = $A.set<byte>(buf, off, $A.int2byte(n))
  val () = $A.set<byte>(buf, off + 1, $A.int2byte(0))
  val () = $A.write_text(buf, off + 2, $A.text_lit(s), n)
in off + 2 + n end

(* s at off, its bytes only; the offset after it *)
fn put_text {l:agz}{o:nat}{n:pos | n < 256; o + n <= CAP}
  (buf: !$A.arr(byte, l, CAP), off: int o, s: string n): int(o + n) = let
  val n = g1u2i(string1_length(s))
  val () = $A.write_text(buf, off, $A.text_lit(s), n)
in off + n end

(* One byte at off; the offset after it *)
fn put_byte {l:agz}{o:nat | o + 1 <= CAP}{v:nat | v < 256}
  (buf: !$A.arr(byte, l, CAP), off: int o, v: int v): int(o + 1) = let
  val () = $A.set<byte>(buf, off, $A.int2byte(v))
in off + 1 end

(* ATTACH_SHADOW: [22][host id][root id] *)
fn op_attach {l:agz}{o:nat}{a,b:pos | a < 256; b < 256; o + 1 + 2 + a + 2 + b <= CAP}
  (buf: !$A.arr(byte, l, CAP), off: int o, host: string a, root: string b): int(o + 1 + 2 + a + 2 + b) = let
  val off = put_byte(buf, off, 22)
  val off = put_name(buf, off, host)
in put_name(buf, off, root) end

(* CREATE_ELEMENT: [4][id][parent id][u8 tag length][tag] *)
fn op_create {l:agz}{o:nat}{a,b,c:pos | a < 256; b < 256; c < 256; o + 1 + 2 + a + 2 + b + 1 + c <= CAP}
  (buf: !$A.arr(byte, l, CAP), off: int o, id: string a, parent: string b, tag: string c)
  : int(o + 1 + 2 + a + 2 + b + 1 + c) = let
  val off = put_byte(buf, off, 4)
  val off = put_name(buf, off, id)
  val off = put_name(buf, off, parent)
  val off = put_byte(buf, off, g1u2i(string1_length(tag)))
in put_text(buf, off, tag) end

(* SET_ATTR: [2][id][u8 name length][name][u16 value length][value] *)
fn op_attr {l:agz}{o:nat}{a,b,c:pos | a < 256; b < 256; c < 256; o + 1 + 2 + a + 1 + b + 2 + c <= CAP}
  (buf: !$A.arr(byte, l, CAP), off: int o, id: string a, name: string b, value: string c)
  : int(o + 1 + 2 + a + 1 + b + 2 + c) = let
  val off = put_byte(buf, off, 2)
  val off = put_name(buf, off, id)
  val off = put_byte(buf, off, g1u2i(string1_length(name)))
  val off = put_text(buf, off, name)
  val off = put_byte(buf, off, g1u2i(string1_length(value)))
  val off = put_byte(buf, off, 0)
in put_text(buf, off, value) end

(* SET_TEXT: [1][id][u16 text length][text] *)
fn op_text {l:agz}{o:nat}{a,b:pos | a < 256; b < 256; o + 1 + 2 + a + 2 + b <= CAP}
  (buf: !$A.arr(byte, l, CAP), off: int o, id: string a, text: string b): int(o + 1 + 2 + a + 2 + b) = let
  val off = put_byte(buf, off, 1)
  val off = put_name(buf, off, id)
  val off = put_byte(buf, off, g1u2i(string1_length(text)))
  val off = put_byte(buf, off, 0)
in put_text(buf, off, text) end

(* REMOVE_CHILD: [5][id], REMOVE_CHILDREN: [3][id] *)
fn op_remove {l:agz}{o:nat}{a:pos | a < 256; o + 1 + 2 + a <= CAP}
  (buf: !$A.arr(byte, l, CAP), off: int o, id: string a): int(o + 1 + 2 + a) = let
  val off = put_byte(buf, off, 5)
in put_name(buf, off, id) end

fn op_empty {l:agz}{o:nat}{a:pos | a < 256; o + 1 + 2 + a <= CAP}
  (buf: !$A.arr(byte, l, CAP), off: int o, id: string a): int(o + 1 + 2 + a) = let
  val off = put_byte(buf, off, 3)
in put_name(buf, off, id) end

(* CLONE_NODE: [8][new id][source id][parent id] *)
fn op_clone {l:agz}{o:nat}{a,b,c:pos | a < 256; b < 256; c < 256; o + 1 + 2 + a + 2 + b + 2 + c <= CAP}
  (buf: !$A.arr(byte, l, CAP), off: int o, id: string a, source: string b, parent: string c)
  : int(o + 1 + 2 + a + 2 + b + 2 + c) = let
  val off = put_byte(buf, off, 8)
  val off = put_name(buf, off, id)
  val off = put_name(buf, off, source)
in put_name(buf, off, parent) end

(* A root with a named slot and an unnamed one, and an element under it with
   an element under that, changed twice by its id *)
fn slots {l:agz} (buf: !$A.arr(byte, l, CAP)): void = let
  val off = op_attach(buf, 0, "h-slots", "r-slots")
  val off = op_create(buf, off, "s-named", "r-slots", "slot")
  val off = op_attr(buf, off, "s-named", "name", "a")
  val off = op_create(buf, off, "s-default", "r-slots", "slot")
  val off = op_create(buf, off, "wrap", "r-slots", "div")
  val off = op_create(buf, off, "inner", "wrap", "span")
  val off = op_text(buf, off, "inner", "in")
  val off = op_attr(buf, off, "inner", "title", "t1")
  val off = op_attr(buf, off, "inner", "title", "t2")
in $DM.dom_flush(buf, off) end

(* An element under a root removed by its id *)
fn edit {l:agz} (buf: !$A.arr(byte, l, CAP)): void = let
  val off = op_attach(buf, 0, "h-edit", "r-edit")
  val off = op_create(buf, off, "e-keep", "r-edit", "div")
  val off = op_create(buf, off, "e-gone", "r-edit", "div")
  val off = op_text(buf, off, "e-keep", "kept")
  val off = op_remove(buf, off, "e-gone")
in $DM.dom_flush(buf, off) end

(* A root emptied, and filled again *)
fn refill {l:agz} (buf: !$A.arr(byte, l, CAP)): void = let
  val off = op_attach(buf, 0, "h-refill", "r-refill")
  val off = op_create(buf, off, "f-first", "r-refill", "div")
  val off = op_empty(buf, off, "r-refill")
  val off = op_create(buf, off, "f-second", "r-refill", "div")
  val off = op_text(buf, off, "f-second", "second")
in $DM.dom_flush(buf, off) end

(* Every way it ends but the attaching, in one flush, and an operation after
   each of them, which is still applied: a second root on a host with one, a
   list, an element that is not there, a root as the host, a root id that
   names an element, two hosts whose attachShadow the test made throw
   other errors, and a host attached after them *)
fn refused {l:agz} (buf: !$A.arr(byte, l, CAP)): void = let
  val off = op_attach(buf, 0, "h-slots", "r-twice")
  val off = op_attach(buf, off, "list", "r-list")
  val off = op_attach(buf, off, "nowhere", "r-nowhere")
  val off = op_attach(buf, off, "r-slots", "r-of-root")
  val off = op_attach(buf, off, "h-plain", "marker")
  val off = op_attach(buf, off, "h-stub", "r-stub")
  val off = op_attach(buf, off, "h-stub-other", "r-stub-other")
  val off = op_text(buf, off, "marker", "after")
  val off = op_attach(buf, off, "h-last", "r-last")
  val off = op_create(buf, off, "l1", "r-last", "div")
in $DM.dom_flush(buf, off) end

(* A copy of a host has no root *)
fn cloned {l:agz} (buf: !$A.arr(byte, l, CAP)): void = let
  val off = op_clone(buf, 0, "h-copy", "h-slots", "sheet")
in $DM.dom_flush(buf, off) end

(* A root whose host left the page is forgotten: what is made under it is
   made nowhere *)
fn gone {l:agz} (buf: !$A.arr(byte, l, CAP)): void = let
  val off = op_attach(buf, 0, "h-gone", "r-gone")
  val off = op_remove(buf, off, "h-gone")
  val off = op_create(buf, off, "g-late", "r-gone", "div")
in $DM.dom_flush(buf, off) end

(* Then the operation in a flush of the old form stops it (check.mjs runs the
   same app through bridge-package-info.js, the form before) *)
implement main0 () = let
  val buf = $A.alloc<byte>(CAP)
  val () = slots(buf)
  val () = edit(buf)
  val () = refill(buf)
  val () = refused(buf)
  val () = cloned(buf)
  val () = gone(buf)
in $A.free<byte>(buf) end
