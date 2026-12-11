#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.sats"
staload OU = "wasm.bats-packages.dev/bridge/src/outside.sats"

fn free_text (t: $R.option([k:nat] $DC.dblob(k))): void =
  case+ t of ~$R.some(b) => $DC.blob_free(b) | ~$R.none() => ()

(* The answers of the open, decompress, store and read twins, each taken apart in
   every case, each file, blob and text freed *)
fn opened (a: $OU.opened_outside_answer): void =
  case+ a of
  | ~$OU.OpenFileOutside(f) => $OU.file_close_outside(f)
  | ~$OU.OpenNoFileOutside() => ()
  | ~$OU.OpenReadFailedOutside(t) => free_text(t)
  | ~$OU.OpenThrownOutside(t) => free_text(t)
  | ~$OU.OpenUnexpectedOutside(_, t) => free_text(t)

fn decompressed (a: $OU.decompressed_outside_answer): void =
  case+ a of
  | ~$OU.DecompressBytesOutside(b) => $OU.blob_free_outside(b)
  | ~$OU.DecompressUnsupportedOutside(t) => free_text(t)
  | ~$OU.DecompressRejectedOutside(t) => free_text(t)
  | ~$OU.DecompressThrownOutside(t) => free_text(t)
  | ~$OU.DecompressUnexpectedOutside(_, t) => free_text(t)

fn stored (a: $OU.stored_outside_answer): void =
  case+ a of
  | ~$OU.StoreKeptOutside() => ()
  | ~$OU.StoreNoDatabaseOutside(t) => free_text(t)
  | ~$OU.StoreAbortedOutside(t) => free_text(t)
  | ~$OU.StoreThrownOutside(t) => free_text(t)
  | ~$OU.StoreUnexpectedOutside(_, t) => free_text(t)

fn looked_up (a: $OU.file_lookup_outside_answer): void =
  case+ a of
  | ~$OU.LookupFileOutside(f) => $OU.file_close_outside(f)
  | ~$OU.LookupNothingOutside() => ()
  | ~$OU.LookupNoDatabaseOutside(t) => free_text(t)
  | ~$OU.LookupReadFailedOutside(t) => free_text(t)
  | ~$OU.LookupThrownOutside(t) => free_text(t)
  | ~$OU.LookupUnexpectedOutside(_, t) => free_text(t)

fn open_at {li:agz}{ni:pos} (id: !$A.borrow(byte, li, ni), n: int ni): void =
  $P.finish<$OU.opened_outside_answer>($OU.file_open_at_outside_answer(id, n, 0), llam (a) => opened(a))

fn dropped (): void =
  $P.finish<$OU.opened_outside_answer>($OU.dropped_open_at_outside_answer(0), llam (a) => opened(a))

fn decompress {lb:agz}{n:pos}{cs:$A.cells}
  (pf: $OU.OUTSIDE_READ(cs) | data: !$A.cborrow(lb, n, cs), n: int n): void =
  $P.finish<$OU.decompressed_outside_answer>(
    $OU.decompress_outside_answer(pf | data, n, $DC.Gzip()), llam (a) => decompressed(a))

fn put_file {lk:agz}{nk:pos}{n:nat}
  (key: !$A.borrow(byte, lk, nk), nk: int nk, f: !$OU.infile_outside(n)): void =
  $P.finish<$OU.stored_outside_answer>($OU.file_idb_put_outside_answer(key, nk, f), llam (a) => stored(a))

fn remove_file {lk:agz}{nk:pos} (key: !$A.borrow(byte, lk, nk), nk: int nk): void =
  $P.finish<$OU.stored_outside_answer>($OU.file_idb_delete_outside_answer(key, nk), llam (a) => stored(a))

fn get_file {lk:agz}{nk:pos} (key: !$A.borrow(byte, lk, nk), nk: int nk): void =
  $P.finish<$OU.file_lookup_outside_answer>($OU.file_idb_get_outside_answer(key, nk), llam (a) => looked_up(a))
