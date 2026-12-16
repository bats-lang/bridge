(* outside_keys -- the keys of the second IndexedDB database, bats-outside
   (bridge#341; keyword: outside-keys)

   The keys of the store files of bats-outside, which only file_idb_put_outside
   writes (outside.bats), listed as idb_list_keys lists the keys of the bats
   database: for each key, its length as a u16 little-endian and the key, in
   UTF-8, in the order IndexedDB keeps them. The listing opens the database
   itself, with the same name, version and store as openOutsideDB, so it can
   write down whether the database was there before it (an upgrade from
   version 0 is the database made now). An open and a read that fail carry the
   error the browser gave, decoded once by idb.bats (browser_reason). The keys
   are not outside bytes: they are names the program wrote, an ordinary blob.
   Which key, and what is done with it (quire#1474's migration), is the app's.

   A module of its own, beside outside.bats, because it adds an import to the
   wasm module (the bridge forms produce_bridge_outside_keys and
   produce_bridge_app_outside_keys carry it): a dependent that stages
   outside.bats with a bridge form made before it must still instantiate (the
   overlap rule of repository-prototype's CLAUDE.md). *)

#include "share/atspre_staload.hats"
staload "./decompress.bats"
staload "./idb.bats"

#use promise as P
#use result as R

(* ============================================================
   Public API
   ============================================================ *)

(* What listing the keys found, each outcome its own. Linear (the keys, a
   reason, a text): one consumer takes it apart with case+ ~; one no consumer
   takes is freed by promise's dispose *)
#pub datavtype outside_keys_answer =
  | OutsideKeysFound of ([n:nat] dblob(n))
      (* for each key, a u16 little-endian length and the key (UTF-8) *)
  | OutsideKeysAbsent                                (* there was no database: the open made it, and it holds no key *)
  | OutsideKeysEmpty                                 (* the store holds no key *)
  | OutsideKeysNoDatabase of (browser_reason)        (* the database could not be opened *)
  | OutsideKeysReadFailed of (browser_reason)        (* the read, or its transaction, failed or aborted *)
  | OutsideKeysUnfit of $R.option([n:nat] dblob(n))
      (* a key that is not a string, or is over 65535 bytes, so it has no
         u16 length: that key as text (googleSay's form), none when JS
         could not write it down *)
  | OutsideKeysUnexpected of (idb_unexpected, Int)   (* an answer bridge does not recognise, and its code *)

(* Every key of the store files of bats-outside *)
#pub fun file_idb_list_keys_outside(): $P.promise(outside_keys_answer, $P.Chained)

(* ============================================================
   WASM implementation
   ============================================================ *)

#target wasm begin

$UNSAFE begin
%{
extern void bats_js_file_idb_list_keys_outside(int);
%}
extern fun _bats_js_file_idb_list_keys_outside
  (resolver_id: int): void = "mac#bats_js_file_idb_list_keys_outside"
end

(* JS's code for a blob, as a handle: bridge's own atoms are the only
   ones that give one *)
fn _claimed_blob (code: int): $R.option([n:nat] dblob(n)) =
  blob_claim($UNSAFE begin $UNSAFE.cast{blob_handle}(code) end)

(* A blob JS handed out with a code bridge does not take apart is not left
   pending: it is claimed and freed *)
fn _discard (handle: int): void =
  if handle > 0 then
    (case+ _claimed_blob(handle) of
     | ~$R.some(blob) => blob_free(blob)
     | ~$R.none() => ())
  else ()

fn _free_text (text: $R.option([n:nat] dblob(n))): void =
  case+ text of ~$R.some(blob) => blob_free(blob) | ~$R.none() => ()

(* A failure JS wrote down, -(kind + 8 * handle): the reason the handle names *)
fn _no_database (handle: int, code: Int): outside_keys_answer =
  case+ browser_reason_of_handle(handle) of
  | ~$R.some(reason) => OutsideKeysNoDatabase(reason)
  | ~$R.none() => OutsideKeysUnexpected(UnclaimedHandle(), code)

fn _read_failed (handle: int, code: Int): outside_keys_answer =
  case+ browser_reason_of_handle(handle) of
  | ~$R.some(reason) => OutsideKeysReadFailed(reason)
  | ~$R.none() => OutsideKeysUnexpected(UnclaimedHandle(), code)

fn _unfit (handle: int, code: Int): outside_keys_answer =
  if handle = 0 then OutsideKeysUnfit($R.none())
  else (case+ _claimed_blob(handle) of
    | ~$R.some(blob) => OutsideKeysUnfit($R.some(blob))
    | ~$R.none() => OutsideKeysUnexpected(UnclaimedHandle(), code))

(* JS's codes: the keys' blob (positive), 0 the store holds no key, and
   -(kind + 8 * handle): kind 1 the open failed and 2 the read failed (the
   handle the error written down, 0 for none), 3 there was no database (no
   handle), 4 a key it cannot write (the handle that key as text, 0 for none).
   Any other code, and a handle JS did not hand out, is unexpected *)
fn _answer (code: Int): outside_keys_answer =
  if code > 0 then (case+ _claimed_blob(code) of
    | ~$R.some(blob) => OutsideKeysFound(blob)
    | ~$R.none() => OutsideKeysUnexpected(UnclaimedHandle(), code))
  else if code = 0 then OutsideKeysEmpty()
  else let
    val magnitude = ~code
    val kind = magnitude % 8
    val handle = magnitude / 8
  in
    if kind = 1 then _no_database(handle, code)
    else if kind = 2 then _read_failed(handle, code)
    else if kind = 3 then (if handle = 0 then OutsideKeysAbsent()
      else let val () = _discard(handle) in OutsideKeysUnexpected(UnknownCode(), code) end)
    else if kind = 4 then _unfit(handle, code)
    else let val () = _discard(handle) in OutsideKeysUnexpected(UnknownCode(), code) end
  end

(* An answer nobody took: its keys, reason or text freed *)
implement $P.dispose<outside_keys_answer>(answer) =
  case+ answer of
  | ~OutsideKeysFound(blob) => blob_free(blob)
  | ~OutsideKeysAbsent() => ()
  | ~OutsideKeysEmpty() => ()
  | ~OutsideKeysNoDatabase(reason) => browser_reason_free(reason)
  | ~OutsideKeysReadFailed(reason) => browser_reason_free(reason)
  | ~OutsideKeysUnfit(text) => _free_text(text)
  | ~OutsideKeysUnexpected(_, _) => ()

implement file_idb_list_keys_outside() = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_file_idb_list_keys_outside(id)
in $P.and_then<Int><outside_keys_answer>(p, llam (code) =>
  $P.ret<outside_keys_answer>(_answer(code))) end

end (* #target wasm *)
