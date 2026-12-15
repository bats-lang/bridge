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

   Put, get, delete and the key listing (bridge#330), the prefix read
   (bridge#331), the batch (bridge#332) and the update (bridge#333). *)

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

(* What an update writes, decided from what it read (idb.bats's writeback). KvWrite
   puts the bytes under the key that was read. KvWriteBatch applies a batch in
   kv_write_all's layout as kv_write_all does, so what it writes (the key read,
   other keys, or both) is kept together or not at all; the key need not appear
   in it. Neither writes after a read that failed. Linear: the bytes are freed
   after they are handed over (or, when nothing may be written, without). *)
#pub datavtype kv_writeback =
  | KvKeep                                                      (* write nothing *)
  | {l:agz}{n:nat} KvWrite of ($A.arr(byte, l, n), int n)       (* put these bytes under the key *)
  | {l:agz}{n:nat} KvWriteBatch of ($A.arr(byte, l, n), int n)  (* apply this batch *)

(* How an update ended (keyword: kv-update). KvNotUpdated carries why nothing
   was written after a good read, as a kv_stored that is never KvStored: a write
   that failed, bytes that are no batch (KvBatchMalformed), or a journal that could not be replayed (KvJournalMalformed, and the
   closure is then not run: nothing was read). *)
#pub datavtype kv_updated =
  | KvUpdated                                 (* the closure's bytes were kept *)
  | KvKeptAsRead                              (* nothing was written (KvKeep) *)
  | KvUpdateUnreadable of (kv_cause)          (* the key could not be read: the closure was told, and nothing was written *)
  | KvNotUpdated of (kv_stored)               (* the read was fine and the write was not kept *)

(* Read, decide and write with no other write between (idb_update's shape, over
   the store's queue: the calls run one after another, so what the closure is
   given is what the call before it left). The closure is given what the key
   holds (KvAbsent, KvFound, or KvUnreadable(cause)) and answers at once with
   what to write; two updates of one key never overwrite each other's change:
   the second reads what the first wrote. The closure runs exactly once and is
   freed, even when the read failed (it is then told KvUnreadable and nothing is
   written, whatever it answers), except when a journal that is there cannot be
   replayed. It must not wait. In a browser it is idb_update, one transaction. *)
#pub fun kv_update
  : {lk:agz}{nk:pos}
  (!$A.borrow(byte, lk, nk), int nk,
   (kv_lookup) -<lincloptr1> kv_writeback) -> $P.promise(kv_updated, $P.Chained)

(* An update's JS has read the key and the closure is run now, with the read's code
   (store_file's: a blob's handle, 0 nothing there, or a negative code; -9 frees
   the closure without running it); the bytes it answers are handed back to JS
   (bats_js_kv_update_write, bats_js_kv_update_batch) before this returns *)
#pub fun on_kv_update_apply
  (resolver_id: int, code: Int): void = "ext#bats_kv_update_apply"

(* ============================================================
   WASM implementation
   ============================================================ *)

#target wasm begin

$UNSAFE begin
%{
extern void bats_js_kv_keys(void*, int, int);
extern void bats_js_kv_prefix(void*, int, int);
extern void bats_js_kv_write_all(void*, int, int);
extern void bats_js_kv_update(void*, int, int);
extern void bats_js_kv_update_write(int, void*, int);
extern void bats_js_kv_update_batch(int, void*, int);
extern void bats_idb_update_hold(int, void*);
extern void *bats_idb_update_take(int);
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
extern fun _bats_js_kv_update
  (key: ptr, key_len: int, resolver_id: int)
  : void = "mac#bats_js_kv_update"
extern fun _bats_js_kv_update_write
  (resolver_id: int, data: ptr, len: int)
  : void = "mac#bats_js_kv_update_write"
extern fun _bats_js_kv_update_batch
  (resolver_id: int, data: ptr, len: int)
  : void = "mac#bats_js_kv_update_batch"
extern fun _kv_update_hold
  (resolver_id: int, closure: ptr): void = "mac#bats_idb_update_hold"
extern fun _kv_update_take
  (resolver_id: int): ptr = "mac#bats_idb_update_take"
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

implement $P.dispose<kv_updated>(outcome) =
  case+ outcome of
  | ~KvUpdated() => ()
  | ~KvKeptAsRead() => ()
  | ~KvUpdateUnreadable(cause) => kv_cause_free(cause)
  | ~KvNotUpdated(stored) => $P.dispose<kv_stored>(stored)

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

(* ---- update (bridge#333, keyword: kv-update) ---- *)

(* JS's codes for what the key held when the closure is run: the file's blob
   (positive), 0 no such file, -1 no plugin here, -2 the file holds nothing,
   -3 the plugin rejected a call, -4 something threw (the text kept by the
   call's number) *)
fn _of_file_code (code: Int, resolver_id: int): kv_lookup =
  if code > 0 then (case+ _claimed(code) of
    | ~$R.some(blob) =>
      if blob_len(blob) > 0 then KvFound(blob)
      else let val () = blob_free(blob) in KvUnreadable(FileUnexpected(code)) end
    | ~$R.none() => KvUnreadable(FileUnexpected(code)))
  else if code = 0 then KvAbsent()
  else if code = ~1 then KvUnreadable(FileNotHere())
  else if code = ~2 then KvUnreadable(FileEmpty())
  else if code = ~3 then KvUnreadable(FileRejected(store_file_text(resolver_id)))
  else if code = ~4 then KvUnreadable(FileThrown(store_file_text(resolver_id)))
  else KvUnreadable(FileUnexpected(code))

fn _kv_readable (found: !kv_lookup): bool =
  case+ found of
  | KvFound(_) => true
  | KvAbsent() => true
  | KvUnreadable(_) => false

(* Runs the closure held under the id, once, with the read's code: what it
   answers is handed to JS when the read was good, and freed either way; the
   closure is freed. Code -9: the closure is freed and not run *)
fn _kv_update_run (id: int, code: Int): void = let
  val held = _kv_update_take(id)
in
  if ptr_isnot_null(held) then let
    val decide = $UNSAFE begin
      $UNSAFE.castvwtp0{(kv_lookup) -<lincloptr1> kv_writeback}(held) end
  in
    if code = ~9 then
      cloptr_free($UNSAFE begin $UNSAFE.castvwtp0{cloptr(void)}(decide) end)
    else let
      val answer = _of_file_code(code, id)
      val readable = _kv_readable(answer)
      val answered = decide(answer)
      val () = cloptr_free($UNSAFE begin $UNSAFE.castvwtp0{cloptr(void)}(decide) end)
    in
      case+ answered of
      | ~KvKeep() => ()
      | ~KvWrite(data, len) => let
          val () = if readable then _bats_js_kv_update_write(id,
            $UNSAFE begin $UNSAFE.castvwtp1{ptr}(data) end, len)
        in $A.free<byte>(data) end
      | ~KvWriteBatch(data, len) => let
          val () = if readable then _bats_js_kv_update_batch(id,
            $UNSAFE begin $UNSAFE.castvwtp1{ptr}(data) end, len)
        in $A.free<byte>(data) end
    end
  end
  else ()
end

implement on_kv_update_apply(resolver_id, code) = _kv_update_run(resolver_id, code)

(* JS's codes for an update's end: 1 the bytes were kept, 2 nothing was
   written, -101 to -104 the read failed with the code -1 to -4 (as the
   closure was told: no plugin, empty, rejected, threw), -2 to -6 a write
   failed as a batch's does (_of_batch) *)
fn _of_updated (code: Int, resolver_id: int): kv_updated =
  if code = 1 then KvUpdated()
  else if code = 2 then KvKeptAsRead()
  else if code = ~101 then KvUpdateUnreadable(FileNotHere())
  else if code = ~102 then KvUpdateUnreadable(FileEmpty())
  else if code = ~103 then KvUpdateUnreadable(FileRejected(store_file_text(resolver_id)))
  else if code = ~104 then KvUpdateUnreadable(FileThrown(store_file_text(resolver_id)))
  else if code <= ~2 && code >= ~6 then KvNotUpdated(_of_batch(code, resolver_id))
  else KvNotUpdated(KvWriteUnexpected(code))

fn _idb_writeback (w: kv_writeback): writeback =
  case+ w of
  | ~KvKeep() => Keep()
  | ~KvWrite(data, len) => Write(data, len)
  | ~KvWriteBatch(data, len) => WriteBatch(data, len)

fn _of_idb_updated (u: updated): kv_updated =
  case+ u of
  | ~Updated() => KvUpdated()
  | ~KeptAsRead() => KvKeptAsRead()
  | ~UpdateUnreadable(c) => KvUpdateUnreadable(ViaIdb(c))
  | ~NotUpdated(f) => (case+ f of
    | ~BadBatch() => KvNotUpdated(KvBatchMalformed())
    | ~WriteNoDatabase() => KvNotUpdated(KvNotStoredIdb())
    | ~WriteAborted() => KvNotUpdated(KvNotStoredIdb())
    | ~WriteUnexpected(_, _) => KvNotUpdated(KvNotStoredIdb()))

implement kv_update{lk}{nk}(key, key_len, decide) =
  if is_native_platform() then let
    val @(p, r) = $P.create<Int>()
    val id = $P.stash(r)
    val () = _kv_update_hold(id, $UNSAFE begin $UNSAFE.castvwtp0{ptr}(decide) end)
    val () = _bats_js_kv_update(
      $UNSAFE begin $UNSAFE.castvwtp1{ptr}(key) end, key_len, id)
  in $P.and_then<Int><kv_updated>(p, llam (code) =>
    $P.ret<kv_updated>(_of_updated(code, id))) end
  else
    $P.and_then<updated><kv_updated>(
      idb_update(key, key_len, llam (l) => let
        val answered = decide(_of_idb_lookup(l))
        val () = cloptr_free($UNSAFE begin $UNSAFE.castvwtp0{cloptr(void)}(decide) end)
      in _idb_writeback(answered) end), llam (u) =>
      $P.ret<kv_updated>(_of_idb_updated(u)))

end (* #target wasm *)
