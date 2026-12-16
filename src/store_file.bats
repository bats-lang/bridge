(* store_file -- files the app keeps for itself, one for each key

   App (Capacitor) only: files in the app's own files directory (DATA),
   under store/, through the Filesystem plugin (plugins.bats). A WebView's
   storage (IndexedDB) can be evicted and the Android WebView refuses to
   make it persistent (bats-lang/quire#1449); a file of the files directory
   is removed only by an uninstall or by Clear data. A key is the bytes of a
   name, and JS writes it as a file name by percent-escaping every byte but
   A-Z, a-z, 0-9, '_' and '-' (so two keys never share a file, and no key
   names a directory, '..' or a temporary file, whose name has a '.').
   A write is a temporary file, store/<name>.tmp, written whole and then
   renamed over store/<name>: a write that fails before the rename leaves the
   file as it was. (Whether the plugin's rename replaces a file that is
   there is the plugin's: if it refuses, the write answers
   StoreRenameRejected, never done.) Not backed up (Auto Backup keeps
   backup/ only, backup_file.bats). Keyword: store-file. *)

#include "share/atspre_staload.hats"
staload "./decompress.bats"

#use array as A
#use promise as P
#use result as R

(* ============================================================
   Public API
   ============================================================ *)

(* How a write ended, each outcome its own. The text is what the plugin
   rejected with or what threw, none when JS could not write it down.
   Linear (the text): one consumer takes it apart with case+ ~; one no
   consumer takes is freed by promise's dispose. *)
#pub datavtype store_write_answer =
  | StoreWriteDone                                         (* written whole, and renamed over the file *)
  | StoreWriteNotHere                                      (* no plugin here *)
  | StoreWriteRejected of $R.option([n:nat] dblob(n))      (* the plugin rejected writing the temporary file *)
  | StoreRenameRejected of $R.option([n:nat] dblob(n))     (* the temporary file is written, the plugin rejected the rename *)
  | StoreWriteThrown of $R.option([n:nat] dblob(n))        (* a call or reading the name or the bytes threw *)
  | StoreWriteUnexpected of Int                            (* a code JS never gives *)

(* What reading a file found, each outcome its own *)
#pub datavtype store_read_answer =
  | StoreReadFound of ([n:pos] dblob(n))                   (* the file's bytes, a blob JS keeps until it is freed *)
  | StoreReadNone                                          (* no such file *)
  | StoreReadNotHere                                       (* no plugin here *)
  | StoreReadEmpty                                         (* the file holds nothing *)
  | StoreReadRejected of $R.option([n:nat] dblob(n))
  | StoreReadThrown of $R.option([n:nat] dblob(n))
  | StoreReadUnexpected of Int

(* The names in store/, each as the file's own name (the escaped key, and
   a leftover temporary file with its '.tmp'), one on each line: a name has
   no line feed *)
#pub datavtype store_list_answer =
  | StoreListFound of ([n:pos] dblob(n))
  | StoreListNone                                          (* no store/ directory: nothing was ever written *)
  | StoreListNotHere
  | StoreListEmpty                                         (* store/ is there and holds nothing *)
  | StoreListRejected of $R.option([n:nat] dblob(n))
  | StoreListThrown of $R.option([n:nat] dblob(n))
  | StoreListUnexpected of Int

(* How deleting a file ended *)
#pub datavtype store_delete_answer =
  | StoreDeleteDone
  | StoreDeleteNone                                        (* no such file *)
  | StoreDeleteNotHere
  | StoreDeleteRejected of $R.option([n:nat] dblob(n))
  | StoreDeleteThrown of $R.option([n:nat] dblob(n))
  | StoreDeleteUnexpected of Int

(* Whether the app has a Filesystem plugin *)
#pub fun store_file_available(): bool

(* Writes bytes[0, len) as the file of the key name[0, name_len), replacing it *)
#pub fun store_file_write
  {ln:agz}{nn:pos}{lb:agz}{nb:pos}
  (name: !$A.borrow(byte, ln, nn), name_len: int nn,
   bytes: !$A.borrow(byte, lb, nb), len: int nb)
  : $P.promise(store_write_answer, $P.Chained)

#pub fun store_file_read
  {ln:agz}{nn:pos}
  (name: !$A.borrow(byte, ln, nn), name_len: int nn)
  : $P.promise(store_read_answer, $P.Chained)

#pub fun store_file_list(): $P.promise(store_list_answer, $P.Chained)

#pub fun store_file_delete
  {ln:agz}{nn:pos}
  (name: !$A.borrow(byte, ln, nn), name_len: int nn)
  : $P.promise(store_delete_answer, $P.Chained)

(* A write's and a delete's promise of JS's code, decoded with the call's
   number, for the store's outside files (store_outside.bats, bridge#339;
   keyword: store-outside), whose writes and deletes end in the same ways *)
#pub fun store_write_decode
  (p: $P.promise(Int, $P.Pending), resolver_id: int): $P.promise(store_write_answer, $P.Chained)

#pub fun store_delete_decode
  (p: $P.promise(Int, $P.Pending), resolver_id: int): $P.promise(store_delete_answer, $P.Chained)

(* ============================================================
   WASM implementation
   ============================================================ *)

#target wasm begin

$UNSAFE begin
%{
extern int bats_js_store_file_available(void);
extern void bats_js_store_file_write(void*, int, void*, int, int);
extern void bats_js_store_file_read(void*, int, int);
extern void bats_js_store_file_list(int);
extern void bats_js_store_file_delete(void*, int, int);
extern int bats_js_store_file_text(int);
%}
extern fun _bats_js_store_file_available
  (): int = "mac#bats_js_store_file_available"
extern fun _bats_js_store_file_write
  (name: ptr, name_len: int, bytes: ptr, len: int, resolver_id: int)
  : void = "mac#bats_js_store_file_write"
extern fun _bats_js_store_file_read
  (name: ptr, name_len: int, resolver_id: int)
  : void = "mac#bats_js_store_file_read"
extern fun _bats_js_store_file_list
  (resolver_id: int): void = "mac#bats_js_store_file_list"
extern fun _bats_js_store_file_delete
  (name: ptr, name_len: int, resolver_id: int)
  : void = "mac#bats_js_store_file_delete"
extern fun _bats_js_store_file_text
  (resolver_id: int): int = "mac#bats_js_store_file_text"
end

(* JS's code for a blob, as a handle: bridge's own atoms are the only
   ones that give one *)
fn _claimed (code: int): $R.option([n:nat] dblob(n)) =
  blob_claim($UNSAFE begin $UNSAFE.cast{blob_handle}(code) end)

fn _free_text (text: $R.option([n:nat] dblob(n))): void =
  case+ text of ~$R.some(blob) => blob_free(blob) | ~$R.none() => ()

(* What the plugin rejected a call with, or what threw, as text: JS kept it
   under the call's number, and none when it could not be written down *)
fn _text (resolver_id: int): $R.option([n:nat] dblob(n)) = let
  val handle = _bats_js_store_file_text(resolver_id)
in
  if handle <= 0 then $R.none() else _claimed(handle)
end

(* JS's codes: 1 written and renamed, 0 no plugin here, -2 the plugin
   rejected the write, -3 something threw, -4 the plugin rejected the
   rename; any other is a code JS never gives *)
fn _write_answer (code: Int, resolver_id: int): store_write_answer =
  if code = 1 then StoreWriteDone()
  else if code = 0 then StoreWriteNotHere()
  else if code = ~2 then StoreWriteRejected(_text(resolver_id))
  else if code = ~3 then StoreWriteThrown(_text(resolver_id))
  else if code = ~4 then StoreRenameRejected(_text(resolver_id))
  else StoreWriteUnexpected(code)

(* JS's codes: the file's blob (positive), 0 no such file, -1 no plugin here,
   -2 the file holds nothing, -3 the plugin rejected a call, -4 something
   threw. A handle JS did not hand out, or an empty blob, is a code JS never
   gives *)
fn _read_answer (code: Int, resolver_id: int): store_read_answer =
  if code > 0 then (case+ _claimed(code) of
    | ~$R.some(blob) =>
      if blob_len(blob) > 0 then StoreReadFound(blob)
      else let val () = blob_free(blob) in StoreReadUnexpected(code) end
    | ~$R.none() => StoreReadUnexpected(code))
  else if code = 0 then StoreReadNone()
  else if code = ~1 then StoreReadNotHere()
  else if code = ~2 then StoreReadEmpty()
  else if code = ~3 then StoreReadRejected(_text(resolver_id))
  else if code = ~4 then StoreReadThrown(_text(resolver_id))
  else StoreReadUnexpected(code)

(* The same codes for the listing: the names' blob (positive), 0 no store/
   directory, -1 no plugin here, -2 an empty directory, -3, -4 *)
fn _list_answer (code: Int, resolver_id: int): store_list_answer =
  if code > 0 then (case+ _claimed(code) of
    | ~$R.some(blob) =>
      if blob_len(blob) > 0 then StoreListFound(blob)
      else let val () = blob_free(blob) in StoreListUnexpected(code) end
    | ~$R.none() => StoreListUnexpected(code))
  else if code = 0 then StoreListNone()
  else if code = ~1 then StoreListNotHere()
  else if code = ~2 then StoreListEmpty()
  else if code = ~3 then StoreListRejected(_text(resolver_id))
  else if code = ~4 then StoreListThrown(_text(resolver_id))
  else StoreListUnexpected(code)

(* JS's codes: 1 deleted, 0 no such file, -1 no plugin here, -3 the plugin
   rejected the call, -4 something threw *)
fn _delete_answer (code: Int, resolver_id: int): store_delete_answer =
  if code = 1 then StoreDeleteDone()
  else if code = 0 then StoreDeleteNone()
  else if code = ~1 then StoreDeleteNotHere()
  else if code = ~3 then StoreDeleteRejected(_text(resolver_id))
  else if code = ~4 then StoreDeleteThrown(_text(resolver_id))
  else StoreDeleteUnexpected(code)

(* Answers nobody took, freed *)
implement $P.dispose<store_write_answer>(answer) =
  case+ answer of
  | ~StoreWriteDone() => ()
  | ~StoreWriteNotHere() => ()
  | ~StoreWriteRejected(text) => _free_text(text)
  | ~StoreRenameRejected(text) => _free_text(text)
  | ~StoreWriteThrown(text) => _free_text(text)
  | ~StoreWriteUnexpected(_) => ()
implement $P.dispose<store_read_answer>(answer) =
  case+ answer of
  | ~StoreReadFound(blob) => blob_free(blob)
  | ~StoreReadNone() => ()
  | ~StoreReadNotHere() => ()
  | ~StoreReadEmpty() => ()
  | ~StoreReadRejected(text) => _free_text(text)
  | ~StoreReadThrown(text) => _free_text(text)
  | ~StoreReadUnexpected(_) => ()
implement $P.dispose<store_list_answer>(answer) =
  case+ answer of
  | ~StoreListFound(blob) => blob_free(blob)
  | ~StoreListNone() => ()
  | ~StoreListNotHere() => ()
  | ~StoreListEmpty() => ()
  | ~StoreListRejected(text) => _free_text(text)
  | ~StoreListThrown(text) => _free_text(text)
  | ~StoreListUnexpected(_) => ()
implement $P.dispose<store_delete_answer>(answer) =
  case+ answer of
  | ~StoreDeleteDone() => ()
  | ~StoreDeleteNone() => ()
  | ~StoreDeleteNotHere() => ()
  | ~StoreDeleteRejected(text) => _free_text(text)
  | ~StoreDeleteThrown(text) => _free_text(text)
  | ~StoreDeleteUnexpected(_) => ()

implement store_file_available() = _bats_js_store_file_available() > 0

implement store_file_write{ln}{nn}{lb}{nb}(name, name_len, bytes, len) = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_store_file_write(
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(name) end, name_len,
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(bytes) end, len, id)
in $P.and_then<Int><store_write_answer>(p, llam (code) =>
  $P.ret<store_write_answer>(_write_answer(code, id))) end

implement store_file_read{ln}{nn}(name, name_len) = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_store_file_read(
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(name) end, name_len, id)
in $P.and_then<Int><store_read_answer>(p, llam (code) =>
  $P.ret<store_read_answer>(_read_answer(code, id))) end

implement store_file_list() = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_store_file_list(id)
in $P.and_then<Int><store_list_answer>(p, llam (code) =>
  $P.ret<store_list_answer>(_list_answer(code, id))) end

implement store_file_delete{ln}{nn}(name, name_len) = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_store_file_delete(
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(name) end, name_len, id)
in $P.and_then<Int><store_delete_answer>(p, llam (code) =>
  $P.ret<store_delete_answer>(_delete_answer(code, id))) end

implement store_write_decode(p, resolver_id) =
  $P.and_then<Int><store_write_answer>(p, llam (code) =>
    $P.ret<store_write_answer>(_write_answer(code, resolver_id)))

implement store_delete_decode(p, resolver_id) =
  $P.and_then<Int><store_delete_answer>(p, llam (code) =>
    $P.ret<store_delete_answer>(_delete_answer(code, resolver_id)))

end (* #target wasm *)
