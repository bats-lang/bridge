(* store_outside -- an outside file kept in the app's own files (bridge#339;
   keyword: store-outside)

   App (Capacitor) only: files in the app's files directory (DATA), under
   outside/, through the Filesystem plugin, so an outside copy survives what
   evicts the WebView's IndexedDB (bats-outside, file_idb_put_outside), as the
   store files do (store_file.bats, bats-lang/quire#1474). The key is written
   as a file name as store_file writes one (percent-escaped), a write is a
   temporary file renamed over the old one, and the calls go through the
   store's queue, in the order they were made. Only these calls write
   outside/, and only the bytes of an outside file (store_file and kv write
   store/, whose escaped names hold no '/'; backup_file writes backup/), so
   what a read gives back is an outside copy, in the outside table, read
   with OUTSIDE_READ by file_read_outside. Which key, and when, is the app's.

   A module of its own, beside outside.bats, because it adds imports to the
   wasm module (the bridge forms produce_bridge_store_outside and
   produce_bridge_app_store_outside carry them): a dependent that stages
   outside.bats with a bridge form made before it must still instantiate (the
   overlap rule of repository-prototype's CLAUDE.md). The writes and deletes
   end as the store files' do, so they answer store_file's types. *)

#include "share/atspre_staload.hats"
staload "./decompress.bats"
staload "./outside.bats"
staload "./store_file.bats"

#use array as A
#use promise as P
#use result as R

(* ============================================================
   Public API
   ============================================================ *)

(* What reading an outside file back found, each outcome its own. The text is
   what the plugin rejected with or what threw, none when JS could not write it
   down. Linear (the file, the text): one consumer takes it apart with case+ ~;
   one no consumer takes is freed by promise's dispose *)
#pub datavtype store_read_outside_answer =
  | StoreReadFoundOutside of ([n:nat] infile_outside(n))            (* the file, in the outside table *)
  | StoreReadNoneOutside                                            (* no such file *)
  | StoreReadNotHereOutside                                         (* no plugin here *)
  | StoreReadRejectedOutside of $R.option([n:nat] dblob(n))         (* the plugin rejected a call *)
  | StoreReadThrownOutside of $R.option([n:nat] dblob(n))           (* a call, or reading its answer, threw *)
  | StoreReadUnexpectedOutside of Int                               (* a code JS never gives, or a file it did not hand out *)

(* Writes f's bytes as the outside file of the key name[0, name_len),
   replacing it *)
#pub fun store_file_write_outside
  {ln:agz}{nn:pos}{n:nat}
  (name: !$A.borrow(byte, ln, nn), name_len: int nn, f: !infile_outside(n))
  : $P.promise(store_write_answer, $P.Chained)

(* The outside file of the key, as an outside file *)
#pub fun store_file_read_outside
  {ln:agz}{nn:pos}
  (name: !$A.borrow(byte, ln, nn), name_len: int nn)
  : $P.promise(store_read_outside_answer, $P.Chained)

(* Deletes the outside file of the key *)
#pub fun store_file_delete_outside
  {ln:agz}{nn:pos}
  (name: !$A.borrow(byte, ln, nn), name_len: int nn)
  : $P.promise(store_delete_answer, $P.Chained)

(* ============================================================
   WASM implementation
   ============================================================ *)

#target wasm begin

$UNSAFE begin
%{
extern void bats_js_store_outside_write(void*, int, int, int);
extern void bats_js_store_outside_read(void*, int, int);
extern void bats_js_store_outside_delete(void*, int, int);
extern int bats_js_store_file_text(int);
%}
extern fun _bats_js_store_outside_write
  (name: ptr, name_len: int, handle: int, resolver_id: int)
  : void = "mac#bats_js_store_outside_write"
extern fun _bats_js_store_outside_read
  (name: ptr, name_len: int, resolver_id: int)
  : void = "mac#bats_js_store_outside_read"
extern fun _bats_js_store_outside_delete
  (name: ptr, name_len: int, resolver_id: int)
  : void = "mac#bats_js_store_outside_delete"
extern fun _bats_js_store_outside_text
  (resolver_id: int): int = "mac#bats_js_store_file_text"
end

(* What the plugin rejected a call with, or what threw, as text: JS kept it
   under the call's number (store_file's), none when it could not be written *)
fn _text (resolver_id: int): $R.option([n:nat] dblob(n)) = let
  val handle = _bats_js_store_outside_text(resolver_id)
in
  if handle <= 0 then $R.none()
  else blob_claim($UNSAFE begin $UNSAFE.cast{blob_handle}(handle) end)
end

fn _free_text (text: $R.option([n:nat] dblob(n))): void =
  case+ text of ~$R.some(blob) => blob_free(blob) | ~$R.none() => ()

(* JS's codes for a read: the file's handle in the outside table (positive), 0
   no such file, -1 no plugin here, -3 the plugin rejected a call, -4 something
   threw. A file of no bytes is a file. A handle JS did not hand out is a code
   JS never gives *)
fn _read_answer (code: Int, resolver_id: int): store_read_outside_answer =
  if code > 0 then (case+ file_claim_outside(code) of
    | ~$R.some(f) => StoreReadFoundOutside(f)
    | ~$R.none() => StoreReadUnexpectedOutside(code))
  else if code = 0 then StoreReadNoneOutside()
  else if code = ~1 then StoreReadNotHereOutside()
  else if code = ~3 then StoreReadRejectedOutside(_text(resolver_id))
  else if code = ~4 then StoreReadThrownOutside(_text(resolver_id))
  else StoreReadUnexpectedOutside(code)

(* An answer nobody took: its file closed, its text freed *)
implement $P.dispose<store_read_outside_answer>(answer) =
  case+ answer of
  | ~StoreReadFoundOutside(f) => file_close_outside(f)
  | ~StoreReadNoneOutside() => ()
  | ~StoreReadNotHereOutside() => ()
  | ~StoreReadRejectedOutside(text) => _free_text(text)
  | ~StoreReadThrownOutside(text) => _free_text(text)
  | ~StoreReadUnexpectedOutside(_) => ()

implement store_file_write_outside{ln}{nn}{n}(name, name_len, f) = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_store_outside_write(
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(name) end, name_len, file_handle_outside(f), id)
in store_write_decode(p, id) end

implement store_file_read_outside{ln}{nn}(name, name_len) = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_store_outside_read(
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(name) end, name_len, id)
in $P.and_then<Int><store_read_outside_answer>(p, llam (code) =>
  $P.ret<store_read_outside_answer>(_read_answer(code, id))) end

implement store_file_delete_outside{ln}{nn}(name, name_len) = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_store_outside_delete(
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(name) end, name_len, id)
in store_delete_decode(p, id) end

end (* #target wasm *)
