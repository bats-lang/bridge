(* kv -- a key-value store that does not go away with the WebView

   The idb shapes (idb.bats) with the store in the app's own files
   (store_file.bats) when the page runs in the Capacitor app, and in
   IndexedDB in a browser, so a program stages this module and not the
   backend (bats-lang/quire#1449, bridge#328; keyword: kv). The WebView's
   storage can be evicted and the Android WebView refuses to make it
   persistent; a file of the app's files directory is not.

   The backend is the platform's (is_native_platform): in the app a key is
   a file, and a missing Filesystem plugin is FileNotHere, never a quiet
   fall back to IndexedDB (a store that wrote to the evictable place would
   say it kept the data). Answers are kv's own types: a file's failure is
   none of IndexedDB's causes, and each outcome has a constructor of its
   own. Linear, taken apart with case+ ~; one nobody takes is freed by
   promise's dispose.

   This is the first step (bridge#330): put, get, delete and the key
   listing. The prefix read is bridge#331 and the batch bridge#332; the update
   is bridge#333, and stays in idb until then. *)

#include "share/atspre_staload.hats"
staload "./decompress.bats"
staload "./idb.bats"
staload "./store_file.bats"
staload "./app.bats"

#use array as A
#use promise as P
#use result as R

(* ============================================================
   Public API
   ============================================================ *)

(* Why a read found nothing it could use: IndexedDB's cause (a browser), or
   the file's own (the app) *)
#pub datavtype kv_cause =
  | ViaIdb of (unreadable_cause)
  | FileNotHere                                           (* the app has no Filesystem plugin *)
  | FileEmpty                                             (* the file holds nothing *)
  | FileRejected of $R.option([n:nat] dblob(n))           (* the plugin rejected a call: what, as text *)
  | FileThrown of $R.option([n:nat] dblob(n))             (* something threw: what, as text *)
  | FileUnexpected of Int                                 (* a code JS never gives *)

(* What a read found. A read that failed is KvUnreadable, never KvAbsent,
   so a caller cannot take it for an empty value and write a default over
   data it could not see. *)
#pub datavtype kv_lookup =
  | KvFound of ([n:nat] dblob(n))
  | KvAbsent                                              (* nothing is stored there *)
  | KvUnreadable of (kv_cause)

(* Whether a write (a put or a delete) was kept, each failure its own. A
   delete of a key that is not there is KvStored: the key is not there. *)
#pub datavtype kv_stored =
  | KvStored
  | KvNotStoredIdb                                        (* IndexedDB did not keep it (not told apart further, as idb's stored) *)
  | KvWriteNotHere                                        (* the app has no Filesystem plugin *)
  | KvWriteRejected of $R.option([n:nat] dblob(n))        (* the plugin rejected the write or the delete *)
  | KvRenameRejected of $R.option([n:nat] dblob(n))       (* the file is written whole, the rename over the old one was rejected *)
  | KvWriteThrown of $R.option([n:nat] dblob(n))          (* something threw *)
  | KvBatchMalformed                                      (* write_all: the bytes are no batch, or a put holds no bytes in the app; nothing was written *)
  | KvJournalMalformed                                    (* write_all: the journal a call left is no batch; nothing was written *)
  | KvWriteUnexpected of Int                              (* a code JS never gives *)

#pub fun kv_cause_free (cause: kv_cause): void

(* The decoders of JS's answers, for kv_update.bats (bridge#333; keyword:
   kv-update): a batch's code (_of_batch's), a lookup of IndexedDB, and the
   text kept under a call's number *)
#pub fun kv_stored_of_batch_code (code: Int, resolver_id: int): kv_stored

#pub fun kv_lookup_of_idb (found: lookup): kv_lookup

#pub fun kv_call_text (resolver_id: int): $R.option([n:nat] dblob(n))

(* Stores the value under the key (a value of no bytes is not storable: a
   file that holds nothing reads as KvUnreadable(FileEmpty)) *)
#pub fun kv_put
  : {lk:agz}{nk:pos}{lv:agz}{nv:pos}
  (!$A.borrow(byte, lk, nk), int nk,
   !$A.borrow(byte, lv, nv), int nv) -> $P.promise(kv_stored, $P.Chained)

(* The value stored under the key *)
#pub fun kv_get
  : {lk:agz}{nk:pos}
  (!$A.borrow(byte, lk, nk), int nk) -> $P.promise(kv_lookup, $P.Chained)

(* Deletes the key *)
#pub fun kv_delete
  : {lk:agz}{nk:pos}
  (!$A.borrow(byte, lk, nk), int nk) -> $P.promise(kv_stored, $P.Chained)

(* The keys starting with the prefix, each as a u16le length and its bytes
   (idb_list_keys's layout), KvFound as one blob; KvAbsent when there are
   none. In the app a file whose name is not an escaped key (a leftover
   temporary file, a stranger) is not a key and is not listed. *)
#pub fun kv_list_keys
  : {lb:agz}{n:nat}
  (!$A.borrow(byte, lb, n), int n) -> $P.promise(kv_lookup, $P.Chained)

(* Every entry whose key starts with the prefix (an empty prefix: every
   entry), in key order, KvFound as one blob (idb_get_prefix's layout): for
   each entry a u16 little-endian key length, the key, a u32 little-endian
   value length and the value; KvAbsent when there are none. In the app the
   call runs after the calls before it (store_file.bats's queue), so it sees
   every put and delete made before it, whole. *)
#pub fun kv_get_prefix
  : {lb:agz}{n:nat}
  (!$A.borrow(byte, lb, n), int n) -> $P.promise(kv_lookup, $P.Chained)

(* Applies a batch of operations as one, in the layout of idb_write_all (a u8
   operation, 1 put or 2 delete, a u16le key length that is not 0, the key,
   and for a put a u32le value length and the value). In a browser it is
   idb_write_all, one transaction. In the app files have no transaction across
   files (keyword: kv-journal): the batch is written whole as one file,
   store/journal.batch, by rename, its operations are applied one by one
   (a put of the same bytes and a delete of a key that is not there can be
   repeated), and the journal is deleted. A journal that is there (the app
   died between) is replayed first, by every batch and before the first call
   of a page, so the batch ends entirely applied or entirely absent. A batch
   of no bytes is KvStored; bytes that are no batch are KvBatchMalformed (the
   app also refuses a put of no bytes, which it could not read back). *)
#pub fun kv_write_all
  : {lb:agz}{n:nat}
  (!$A.borrow(byte, lb, n), int n) -> $P.promise(kv_stored, $P.Chained)

(* ============================================================
   WASM implementation
   ============================================================ *)

#target wasm begin

$UNSAFE begin
%{
extern void bats_js_kv_keys(void*, int, int);
extern void bats_js_kv_prefix(void*, int, int);
extern void bats_js_kv_write_all(void*, int, int);
extern int bats_js_store_file_text(int);
%}
extern fun _bats_js_kv_keys
  (key_prefix: ptr, key_prefix_len: int, resolver_id: int)
  : void = "mac#bats_js_kv_keys"
extern fun _bats_js_kv_prefix
  (key_prefix: ptr, key_prefix_len: int, resolver_id: int)
  : void = "mac#bats_js_kv_prefix"
extern fun _bats_js_kv_write_all
  (batch: ptr, batch_len: int, resolver_id: int)
  : void = "mac#bats_js_kv_write_all"
extern fun _bats_js_store_file_text
  (resolver_id: int): int = "mac#bats_js_store_file_text"
end

fn _claimed (code: int): $R.option([n:nat] dblob(n)) =
  blob_claim($UNSAFE begin $UNSAFE.cast{blob_handle}(code) end)

(* What the plugin rejected a call with, or what threw, as text: JS kept it
   under the call's number (store_file's), none when it could not be written *)
fn store_file_text (resolver_id: int): $R.option([n:nat] dblob(n)) = let
  val handle = _bats_js_store_file_text(resolver_id)
in
  if handle <= 0 then $R.none() else _claimed(handle)
end

fn _free_text (text: $R.option([n:nat] dblob(n))): void =
  case+ text of ~$R.some(blob) => blob_free(blob) | ~$R.none() => ()

implement kv_cause_free (cause) =
  case+ cause of
  | ~ViaIdb(c) => unreadable_cause_free(c)
  | ~FileNotHere() => ()
  | ~FileEmpty() => ()
  | ~FileRejected(t) => _free_text(t)
  | ~FileThrown(t) => _free_text(t)
  | ~FileUnexpected(_) => ()

implement $P.dispose<kv_lookup>(found) =
  case+ found of
  | ~KvFound(blob) => blob_free(blob)
  | ~KvAbsent() => ()
  | ~KvUnreadable(cause) => kv_cause_free(cause)

implement $P.dispose<kv_stored>(stored) =
  case+ stored of
  | ~KvStored() => ()
  | ~KvNotStoredIdb() => ()
  | ~KvWriteNotHere() => ()
  | ~KvWriteRejected(t) => _free_text(t)
  | ~KvRenameRejected(t) => _free_text(t)
  | ~KvWriteThrown(t) => _free_text(t)
  | ~KvBatchMalformed() => ()
  | ~KvJournalMalformed() => ()
  | ~KvWriteUnexpected(_) => ()

(* The app's answers, as kv's *)
fn _of_write (a: store_write_answer): kv_stored =
  case+ a of
  | ~StoreWriteDone() => KvStored()
  | ~StoreWriteNotHere() => KvWriteNotHere()
  | ~StoreWriteRejected(t) => KvWriteRejected(t)
  | ~StoreRenameRejected(t) => KvRenameRejected(t)
  | ~StoreWriteThrown(t) => KvWriteThrown(t)
  | ~StoreWriteUnexpected(c) => KvWriteUnexpected(c)

fn _of_delete (a: store_delete_answer): kv_stored =
  case+ a of
  | ~StoreDeleteDone() => KvStored()
  | ~StoreDeleteNone() => KvStored()
  | ~StoreDeleteNotHere() => KvWriteNotHere()
  | ~StoreDeleteRejected(t) => KvWriteRejected(t)
  | ~StoreDeleteThrown(t) => KvWriteThrown(t)
  | ~StoreDeleteUnexpected(c) => KvWriteUnexpected(c)

fn _of_read (a: store_read_answer): kv_lookup =
  case+ a of
  | ~StoreReadFound(b) => KvFound(b)
  | ~StoreReadNone() => KvAbsent()
  | ~StoreReadNotHere() => KvUnreadable(FileNotHere())
  | ~StoreReadEmpty() => KvUnreadable(FileEmpty())
  | ~StoreReadRejected(t) => KvUnreadable(FileRejected(t))
  | ~StoreReadThrown(t) => KvUnreadable(FileThrown(t))
  | ~StoreReadUnexpected(c) => KvUnreadable(FileUnexpected(c))

fn _of_idb_stored (s: stored): kv_stored =
  case+ s of
  | Stored() => KvStored()
  | NotStored() => KvNotStoredIdb()

fn _of_idb_lookup (l: lookup): kv_lookup =
  case+ l of
  | ~Found(b) => KvFound(b)
  | ~Absent() => KvAbsent()
  | ~Unreadable(c) => KvUnreadable(ViaIdb(c))

(* JS's codes for the key listing: the keys' blob (positive), 0 none, -1 no
   plugin here, -3 the plugin rejected a call, -4 something threw (the text
   kept by the call's number, store_file's) *)
fn _of_keys (code: Int, resolver_id: int): kv_lookup =
  if code > 0 then (case+ _claimed(code) of
    | ~$R.some(blob) => KvFound(blob)
    | ~$R.none() => KvUnreadable(FileUnexpected(code)))
  else if code = 0 then KvAbsent()
  else if code = ~1 then KvUnreadable(FileNotHere())
  else if code = ~3 then KvUnreadable(FileRejected(store_file_text(resolver_id)))
  else if code = ~4 then KvUnreadable(FileThrown(store_file_text(resolver_id)))
  else KvUnreadable(FileUnexpected(code))

(* JS's codes for a batch: 1 applied, 0 no plugin here, -2 the plugin rejected
   a call, -3 something threw, -4 a rename was rejected (the text kept by the
   call's number), -5 the bytes are no batch, -6 the journal is no batch *)
fn _of_batch (code: Int, resolver_id: int): kv_stored =
  if code = 1 then KvStored()
  else if code = 0 then KvWriteNotHere()
  else if code = ~2 then KvWriteRejected(store_file_text(resolver_id))
  else if code = ~3 then KvWriteThrown(store_file_text(resolver_id))
  else if code = ~4 then KvRenameRejected(store_file_text(resolver_id))
  else if code = ~5 then KvBatchMalformed()
  else if code = ~6 then KvJournalMalformed()
  else KvWriteUnexpected(code)

implement kv_stored_of_batch_code (code, resolver_id) = _of_batch(code, resolver_id)

implement kv_lookup_of_idb (found) = _of_idb_lookup(found)

implement kv_call_text (resolver_id) = store_file_text(resolver_id)

implement kv_put{lk}{nk}{lv}{nv}(key, key_len, value, value_len) =
  if is_native_platform() then
    $P.and_then<store_write_answer><kv_stored>(
      store_file_write(key, key_len, value, value_len), llam (a) =>
      $P.ret<kv_stored>(_of_write(a)))
  else
    $P.and_then<stored><kv_stored>(
      idb_put(key, key_len, value, value_len), llam (s) =>
      $P.ret<kv_stored>(_of_idb_stored(s)))

implement kv_get{lk}{nk}(key, key_len) =
  if is_native_platform() then
    $P.and_then<store_read_answer><kv_lookup>(
      store_file_read(key, key_len), llam (a) =>
      $P.ret<kv_lookup>(_of_read(a)))
  else
    $P.and_then<lookup><kv_lookup>(
      idb_get(key, key_len), llam (l) =>
      $P.ret<kv_lookup>(_of_idb_lookup(l)))

implement kv_delete{lk}{nk}(key, key_len) =
  if is_native_platform() then
    $P.and_then<store_delete_answer><kv_stored>(
      store_file_delete(key, key_len), llam (a) =>
      $P.ret<kv_stored>(_of_delete(a)))
  else
    $P.and_then<stored><kv_stored>(
      idb_delete(key, key_len), llam (s) =>
      $P.ret<kv_stored>(_of_idb_stored(s)))

implement kv_list_keys{lb}{n}(key_prefix, key_prefix_len) =
  if is_native_platform() then let
    val @(p, r) = $P.create<Int>()
    val id = $P.stash(r)
    val () = _bats_js_kv_keys(
      $UNSAFE begin $UNSAFE.castvwtp1{ptr}(key_prefix) end, key_prefix_len, id)
  in $P.and_then<Int><kv_lookup>(p, llam (code) =>
    $P.ret<kv_lookup>(_of_keys(code, id))) end
  else
    $P.and_then<lookup><kv_lookup>(
      idb_list_keys(key_prefix, key_prefix_len), llam (l) =>
      $P.ret<kv_lookup>(_of_idb_lookup(l)))

implement kv_get_prefix{lb}{n}(key_prefix, key_prefix_len) =
  if is_native_platform() then let
    val @(p, r) = $P.create<Int>()
    val id = $P.stash(r)
    val () = _bats_js_kv_prefix(
      $UNSAFE begin $UNSAFE.castvwtp1{ptr}(key_prefix) end, key_prefix_len, id)
  in $P.and_then<Int><kv_lookup>(p, llam (code) =>
    $P.ret<kv_lookup>(_of_keys(code, id))) end
  else
    $P.and_then<lookup><kv_lookup>(
      idb_get_prefix(key_prefix, key_prefix_len), llam (l) =>
      $P.ret<kv_lookup>(_of_idb_lookup(l)))

implement kv_write_all{lb}{n}(batch, batch_len) =
  if is_native_platform() then let
    val @(p, r) = $P.create<Int>()
    val id = $P.stash(r)
    val () = _bats_js_kv_write_all(
      $UNSAFE begin $UNSAFE.castvwtp1{ptr}(batch) end, batch_len, id)
  in $P.and_then<Int><kv_stored>(p, llam (code) =>
    $P.ret<kv_stored>(_of_batch(code, id))) end
  else
    $P.and_then<stored><kv_stored>(
      idb_write_all(batch, batch_len), llam (s) =>
      $P.ret<kv_stored>(_of_idb_stored(s)))

end (* #target wasm *)
