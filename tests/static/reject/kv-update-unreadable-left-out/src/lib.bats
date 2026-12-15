#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.sats"
staload KV = "wasm.bats-packages.dev/bridge/src/kv.sats"
staload KU = "wasm.bats-packages.dev/bridge/src/kv_update.sats"
staload IDB = "wasm.bats-packages.dev/bridge/src/idb.sats"

fn free_text (t: $R.option([k:nat] $DC.dblob(k))): void =
  case+ t of ~$R.some(b) => $DC.blob_free(b) | ~$R.none() => ()

fn taken_cause (c: $KV.kv_cause): void =
  case+ c of
  | ~$KV.ViaIdb(i) => $IDB.unreadable_cause_free(i)
  | ~$KV.FileNotHere() => ()
  | ~$KV.FileEmpty() => ()
  | ~$KV.FileRejected(t) => free_text(t)
  | ~$KV.FileThrown(t) => free_text(t)
  | ~$KV.FileUnexpected(_) => ()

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

fn taken_lookup (a: $KV.kv_lookup): void =
  case+ a of
  | ~$KV.KvFound(b) => $DC.blob_free(b)
  | ~$KV.KvAbsent() => ()
  | ~$KV.KvUnreadable(c) => taken_cause(c)

(* An update's answer with the unreadable key left out: the app would not say why nothing was written *)
fn f (a: $KU.kv_updated): void =
  case+ a of
  | ~$KU.KvUpdated() => ()
  | ~$KU.KvKeptAsRead() => ()
  | ~$KU.KvNotUpdated(w) => taken_stored(w)

fn g {lk:agz}{nk:pos} (key: !$A.borrow(byte, lk, nk), n: int nk): void =
  $P.finish<$KU.kv_updated>($KU.kv_update(key, n, llam (a) => let
    val () = taken_lookup(a)
  in $KU.KvKeep() end), llam (u) => f(u))
