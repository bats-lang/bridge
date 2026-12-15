(* kv_update -- the kv store's update (bridge#333; keyword: kv-update)

   Read, decide and write with no other write between, over the store's queue
   (kv.bats's types and its backends). It is a module of its own, beside kv.bats,
   because it adds imports to the wasm module (the bridge forms
   produce_bridge_kv_update and produce_bridge_app_kv_update carry them): a
   dependent that stages kv.bats alone, with a bridge form made before it,
   would not instantiate if kv.bats held them (the overlap rule of
   repository-prototype's CLAUDE.md). *)

#include "share/atspre_staload.hats"
staload "./decompress.bats"
staload "./idb.bats"
staload "./store_file.bats"
staload "./kv.bats"
staload "./app.bats"

#use array as A
#use promise as P
#use result as R

(* ============================================================
   Public API
   ============================================================ *)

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

(* ============================================================
   WASM implementation
   ============================================================ *)

#target wasm begin

$UNSAFE begin
%{
extern void bats_js_kv_update(void*, int, int);
extern void bats_js_kv_update_finish(int, int, void*, int, int);
extern void bats_idb_update_hold(int, void*);
extern void *bats_idb_update_take(int);
%}
extern fun _bats_js_kv_update
  (key: ptr, key_len: int, resolver_id: int)
  : void = "mac#bats_js_kv_update"
extern fun _bats_js_kv_update_finish
  (resolver_id: int, kind: int, data: ptr, len: int, end_id: int)
  : void = "mac#bats_js_kv_update_finish"
extern fun _kv_update_hold
  (resolver_id: int, closure: ptr): void = "mac#bats_idb_update_hold"
extern fun _kv_update_take
  (resolver_id: int): ptr = "mac#bats_idb_update_take"
end

fn _claimed (code: int): $R.option([n:nat] dblob(n)) =
  blob_claim($UNSAFE begin $UNSAFE.cast{blob_handle}(code) end)

implement $P.dispose<kv_updated>(outcome) =
  case+ outcome of
  | ~KvUpdated() => ()
  | ~KvKeptAsRead() => ()
  | ~KvUpdateUnreadable(cause) => kv_cause_free(cause)
  | ~KvNotUpdated(stored) => $P.dispose<kv_stored>(stored)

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
  else if code = ~3 then KvUnreadable(FileRejected(kv_call_text(resolver_id)))
  else if code = ~4 then KvUnreadable(FileThrown(kv_call_text(resolver_id)))
  else KvUnreadable(FileUnexpected(code))

fn _kv_readable (found: !kv_lookup): bool =
  case+ found of
  | KvFound(_) => true
  | KvAbsent() => true
  | KvUnreadable(_) => false

(* JS's codes for an update's end: 1 the bytes were kept, 2 nothing was
   written, -101 to -104 the read failed with the code -1 to -4 (as the
   closure was told: no plugin, empty, rejected, threw), -2 to -6 a write
   failed as a batch's does (_of_batch) *)
fn _of_updated (code: Int, resolver_id: int): kv_updated =
  if code = 1 then KvUpdated()
  else if code = 2 then KvKeptAsRead()
  else if code = ~101 then KvUpdateUnreadable(FileNotHere())
  else if code = ~102 then KvUpdateUnreadable(FileEmpty())
  else if code = ~103 then KvUpdateUnreadable(FileRejected(kv_call_text(resolver_id)))
  else if code = ~104 then KvUpdateUnreadable(FileThrown(kv_call_text(resolver_id)))
  else if code <= ~2 && code >= ~6 then KvNotUpdated(kv_stored_of_batch_code(code, resolver_id))
  else KvNotUpdated(KvWriteUnexpected(code))

(* The closure held under the id is run, once, with the read's code, and what it
   answers is handed to JS with a promise of its own for the end (JS writes the
   bytes, or only ends the update: it holds the store's queue until it does).
   kind 0 nothing to write, 1 put these bytes, 2 apply this batch. Code -9: the
   closure is freed and not run. JS reads the bytes before the call returns *)
fn _kv_update_run (id: int, code: Int): $P.promise(kv_updated, $P.Chained) = let
  val held = _kv_update_take(id)
  val @(p, r) = $P.create<Int>()
  val end_id = $P.stash(r)
  val () =
    if ptr_isnot_null(held) then let
      val decide = $UNSAFE begin
        $UNSAFE.castvwtp0{(kv_lookup) -<lincloptr1> kv_writeback}(held) end
    in
      if code = ~9 then let
        val () = cloptr_free($UNSAFE begin $UNSAFE.castvwtp0{cloptr(void)}(decide) end)
      in _bats_js_kv_update_finish(id, 0, the_null_ptr, 0, end_id) end
      else let
        val answer = _of_file_code(code, id)
        val readable = _kv_readable(answer)
        val answered = decide(answer)
        val () = cloptr_free($UNSAFE begin $UNSAFE.castvwtp0{cloptr(void)}(decide) end)
      in
        case+ answered of
        | ~KvKeep() => _bats_js_kv_update_finish(id, 0, the_null_ptr, 0, end_id)
        | ~KvWrite(data, len) => let
            val () = _bats_js_kv_update_finish(id, (if readable then 1 else 0),
              $UNSAFE begin $UNSAFE.castvwtp1{ptr}(data) end, len, end_id)
          in $A.free<byte>(data) end
        | ~KvWriteBatch(data, len) => let
            val () = _bats_js_kv_update_finish(id, (if readable then 2 else 0),
              $UNSAFE begin $UNSAFE.castvwtp1{ptr}(data) end, len, end_id)
          in $A.free<byte>(data) end
      end
    end
    else _bats_js_kv_update_finish(id, 0, the_null_ptr, 0, end_id)
in $P.and_then<Int><kv_updated>(p, llam (c2) =>
  $P.ret<kv_updated>(_of_updated(c2, end_id))) end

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
  in $P.and_then<Int><kv_updated>(p, llam (code) => _kv_update_run(id, code)) end
  else
    $P.and_then<updated><kv_updated>(
      idb_update(key, key_len, llam (l) => let
        val answered = decide(kv_lookup_of_idb(l))
        val () = cloptr_free($UNSAFE begin $UNSAFE.castvwtp0{cloptr(void)}(decide) end)
      in _idb_writeback(answered) end), llam (u) =>
      $P.ret<kv_updated>(_of_idb_updated(u)))

end (* #target wasm *)
