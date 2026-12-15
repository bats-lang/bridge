#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.sats"
staload KV = "wasm.bats-packages.dev/bridge/src/kv.sats"
staload IDB = "wasm.bats-packages.dev/bridge/src/idb.sats"

fn free_text (t: $R.option([k:nat] $DC.dblob(k))): void =
  case+ t of ~$R.some(b) => $DC.blob_free(b) | ~$R.none() => ()

(* A read's cause taken apart in every case: IndexedDB's, or the file's own *)
fn taken_cause (c: $KV.kv_cause): void =
  case+ c of
  | ~$KV.ViaIdb(i) => $IDB.unreadable_cause_free(i)
  | ~$KV.FileNotHere() => ()
  | ~$KV.FileEmpty() => ()
  | ~$KV.FileRejected(t) => free_text(t)
  | ~$KV.FileThrown(t) => free_text(t)
  | ~$KV.FileUnexpected(_) => ()

fn taken_lookup (a: $KV.kv_lookup): void =
  case+ a of
  | ~$KV.KvFound(b) => $DC.blob_free(b)
  | ~$KV.KvAbsent() => ()
  | ~$KV.KvUnreadable(c) => taken_cause(c)

(* A write's answer: stored, or why not, each its own *)
fn taken_stored (a: $KV.kv_stored): void =
  case+ a of
  | ~$KV.KvStored() => ()
  | ~$KV.KvNotStoredIdb() => ()
  | ~$KV.KvWriteNotHere() => ()
  | ~$KV.KvWriteRejected(t) => free_text(t)
  | ~$KV.KvRenameRejected(t) => free_text(t)
  | ~$KV.KvWriteThrown(t) => free_text(t)
  | ~$KV.KvBatchMalformed() => ()
  | ~$KV.KvJournalMalformed() => ()
  | ~$KV.KvWriteUnexpected(_) => ()

fn f {lb:agz}{lc:agz}{n:pos} (key: !$A.borrow(byte, lb, n), value: !$A.borrow(byte, lc, n), n: int n): void = let
  val () = $P.finish<$KV.kv_stored>($KV.kv_put(key, n, value, n), llam (a) => taken_stored(a))
  val () = $P.finish<$KV.kv_lookup>($KV.kv_get(key, n), llam (a) => taken_lookup(a))
  val () = $P.finish<$KV.kv_stored>($KV.kv_delete(key, n), llam (a) => taken_stored(a))
val () = $P.finish<$KV.kv_lookup>($KV.kv_get_prefix(key, n), llam (a) => taken_lookup(a))
  val () = $P.finish<$KV.kv_stored>($KV.kv_write_all(key, n), llam (a) => taken_stored(a))
in $P.finish<$KV.kv_lookup>($KV.kv_list_keys(key, n), llam (a) => taken_lookup(a)) end
