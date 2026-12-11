#target wasm binary
#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload OU = "wasm.bats-packages.dev/bridge/src/outside.bats"
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"
staload WI = "wasm.bats-packages.dev/bridge/src/window.bats"

(* The open, decompress, store and read twins with every outcome their own
   (bridge#280). Each call logs a block: a line that starts with @ (the call), the
   constructor of its answer, and, for an outcome that carries one, the text JS
   wrote (none, or the bytes as they are). The old forms of the open and the
   decompression (kept as they were) are called too. The calls run together, so
   the blocks come in the order the platform answers: check.mjs sorts them *)

fn exact {n:pos | n < 256} (s: string n): [l:agz] $A.arr(byte, l, n) = let
  val n = g1u2i(string1_length(s))
  val a = $A.alloc<byte>(n)
  val () = $A.write_text(a, 0, $A.text_lit(s), n)
in a end

fn lit {n:pos | n < 256} (s: string n): [l:agz] @($A.frozen(byte, l, n, 1), $A.borrow(byte, l, n)) =
  $A.freeze<byte>(exact(s))

fn rel {l:agz}{n:nat} (fz: $A.frozen(byte, l, n, 1), b: $A.borrow(byte, l, n)): void = let
  val () = $A.drop<byte>(fz, b)
in $A.free<byte>($A.thaw<byte>(fz)) end

fn say {n:pos | n < 256} (line: string n): void = let
  val @(fz, b) = lit(line)
  val () = $WI.log($WI.Info(), b, g1u2i(string1_length(line)))
in rel(fz, b) end

(* The text JS wrote, as the next log line (the bytes as they are), and freed *)
fn say_blob {k:nat} (blob: $DC.dblob(k)): void = let
  val k = $DC.blob_len(blob)
in
  if k > 0 then (if k <= 4096 then let
      val out = $A.alloc<byte>(k)
      val () = $DC.blob_read(blob, 0, out, k)
      val @(fz, b) = $A.freeze<byte>(out)
      val () = $WI.log($WI.Info(), b, k)
      val () = $A.drop<byte>(fz, b)
      val () = $A.free<byte>($A.thaw<byte>(fz))
    in $DC.blob_free(blob) end
    else let val () = say("text: long") in $DC.blob_free(blob) end)
  else let val () = say("text: empty") in $DC.blob_free(blob) end
end

fn say_text (text: $R.option([k:nat] $DC.dblob(k))): void =
  case+ text of
  | ~$R.none() => say("text: none")
  | ~$R.some(blob) => say_blob(blob)

fn say_code (code: Int): void =
  if code = 9 then say("unexpected 9")
  else if code = 4242 then say("unexpected 4242")
  else say("unexpected other")

fn taken_open {n:pos | n < 256} (label: string n, a: $OU.opened_outside_answer): void = let
  val () = say(label)
in
  case+ a of
  | ~$OU.OpenFileOutside(f) => let
      val k = $OU.file_size_outside(f)
      val () = (if k = 3 then say("file, 3 bytes") else say("file, other size"))
    in $OU.file_close_outside(f) end
  | ~$OU.OpenNoFileOutside() => say("no file")
  | ~$OU.OpenReadFailedOutside(t) => let val () = say("read failed") in say_text(t) end
  | ~$OU.OpenThrownOutside(t) => let val () = say("thrown") in say_text(t) end
  | ~$OU.OpenUnexpectedOutside(code, t) => let val () = say_code(code) in say_text(t) end
end

fn taken_stored {n:pos | n < 256} (label: string n, a: $OU.stored_outside_answer): void = let
  val () = say(label)
in
  case+ a of
  | ~$OU.StoreKeptOutside() => say("kept")
  | ~$OU.StoreNoDatabaseOutside(t) => let val () = say("no database") in say_text(t) end
  | ~$OU.StoreAbortedOutside(t) => let val () = say("aborted") in say_text(t) end
  | ~$OU.StoreThrownOutside(t) => let val () = say("thrown") in say_text(t) end
  | ~$OU.StoreUnexpectedOutside(code, t) => let val () = say_code(code) in say_text(t) end
end

fn taken_lookup {n:pos | n < 256} (label: string n, a: $OU.file_lookup_outside_answer): void = let
  val () = say(label)
in
  case+ a of
  | ~$OU.LookupFileOutside(f) => let
      val k = $OU.file_size_outside(f)
      val () = (if k = 3 then say("file, 3 bytes") else say("file, other size"))
    in $OU.file_close_outside(f) end
  | ~$OU.LookupNothingOutside() => say("nothing there")
  | ~$OU.LookupNoDatabaseOutside(t) => let val () = say("no database") in say_text(t) end
  | ~$OU.LookupReadFailedOutside(t) => let val () = say("read failed") in say_text(t) end
  | ~$OU.LookupThrownOutside(t) => let val () = say("thrown") in say_text(t) end
  | ~$OU.LookupUnexpectedOutside(code, t) => let val () = say_code(code) in say_text(t) end
end

fn taken_decompress {n:pos | n < 256} (label: string n, a: $OU.decompressed_outside_answer): void = let
  val () = say(label)
in
  case+ a of
  | ~$OU.DecompressBytesOutside(b) => let
      val k = $OU.blob_len_outside(b)
      val () = (if k = 5 then say("bytes, 5")
                else if k = 25 then say("bytes, 25")
                else say("bytes, other length"))
    in $OU.blob_free_outside(b) end
  | ~$OU.DecompressUnsupportedOutside(t) => let val () = say("unsupported") in say_text(t) end
  | ~$OU.DecompressRejectedOutside(t) => let val () = say("rejected") in say_text(t) end
  | ~$OU.DecompressThrownOutside(t) => let val () = say("thrown") in say_text(t) end
  | ~$OU.DecompressUnexpectedOutside(code, t) => let val () = say_code(code) in say_text(t) end
end

(* file i of the input with that id, by the answer form *)
fn open_case {n:pos | n < 256}{m:pos | m < 256} (label: string n, id: string m, i: int): void = let
  val @(iz, ib) = lit(id)
  val p = $OU.file_open_at_outside_answer(ib, g1u2i(string1_length(id)), i)
  val () = rel(iz, ib)
in $P.finish<$OU.opened_outside_answer>(p, llam (a) => taken_open(label, a)) end

(* file i by the old form: it keeps its three answers *)
fn old_open_case {n:pos | n < 256} (label: string n, i: int): void = let
  val @(iz, ib) = lit("picker")
  val p = $OU.file_open_at_outside(ib, 6, i)
  val () = rel(iz, ib)
in $P.finish<$OU.opened_outside>(p, llam (got) => let
  val () = say(label)
in
  case+ got of
  | ~$OU.OpenedOutside(f) => let val () = say("opened") in $OU.file_close_outside(f) end
  | ~$OU.NotOpenedOutside() => say("not opened")
  | ~$OU.OpenFailedOutside() => say("open failed")
end) end

(* The file the old open gives is put under a key, read, deleted and read
   again, each by the answer form *)
fn store_chain {n:nat} (f: $OU.infile_outside(n)): void = let
  val @(kz, kb) = lit("k1")
  val p = $OU.file_idb_put_outside_answer(kb, 2, f)
  val () = rel(kz, kb)
  val () = $OU.file_close_outside(f)
in $P.finish<$OU.stored_outside_answer>(p, llam (st) => let
  val () = taken_stored("@idb 1 put", st)
  val @(gz, gb) = lit("k1")
  val g = $OU.file_idb_get_outside_answer(gb, 2)
  val () = rel(gz, gb)
in $P.finish<$OU.file_lookup_outside_answer>(g, llam (found) => let
  val () = taken_lookup("@idb 2 get", found)
  val @(dz, db) = lit("k1")
  val d = $OU.file_idb_delete_outside_answer(db, 2)
  val () = rel(dz, db)
in $P.finish<$OU.stored_outside_answer>(d, llam (st2) => let
  val () = taken_stored("@idb 3 delete", st2)
  val @(hz, hb) = lit("k1")
  val h = $OU.file_idb_get_outside_answer(hb, 2)
  val () = rel(hz, hb)
in $P.finish<$OU.file_lookup_outside_answer>(h, llam (found2) =>
  taken_lookup("@idb 4 get", found2)) end) end) end) end

fn old_open_then_store (): void = let
  val @(iz, ib) = lit("picker")
  val p = $OU.file_open_at_outside(ib, 6, 0)
  val () = rel(iz, ib)
in $P.finish<$OU.opened_outside>(p, llam (got) =>
  case+ got of
  | ~$OU.OpenedOutside(f) => let val () = say("@old open 0") val () = say("opened") in store_chain(f) end
  | ~$OU.NotOpenedOutside() => say("@old open 0 not opened")
  | ~$OU.OpenFailedOutside() => say("@old open 0 failed")) end

(* The bytes of a GET (outside bytes, with the proof), decompressed by each
   method by the answer form, and by gzip by the old form *)
fn decompress_all {m:pos | m <= 1048576} (b: !$OU.dblob_outside(m), m: int m): void = let
  val a = $A.alloc<byte>(m)
  val @(pfo, pfc, pflent | ba) = $OU.blob_read_outside(b, a, m)
  val @(fz, cb) = $A.barr_freeze(ba)
  val p_gzip = $OU.decompress_outside_answer(pfo | cb, m, $DC.Gzip())
  val p_plain = $OU.decompress_outside_answer(pfo | cb, m, $DC.Uncompressed())
  val p_deflate = $OU.decompress_outside_answer(pfo | cb, m, $DC.Deflate())
  val p_old = $OU.decompress_outside(pfo | cb, m, $DC.Gzip())
  val () = $A.cborrow_drop(fz, cb)
  val back = $A.barr_to_arrx(pflent | $A.barr_thaw(fz))
  val () = $A.free<byte>(back)
  val () = $P.finish<$OU.decompressed_outside_answer>(p_gzip, llam (x) => taken_decompress("@decompress gzip", x))
  val () = $P.finish<$OU.decompressed_outside_answer>(p_plain, llam (x) => taken_decompress("@decompress stored", x))
  val () = $P.finish<$OU.decompressed_outside_answer>(p_deflate, llam (x) => taken_decompress("@decompress deflate", x))
in $P.finish<$OU.decompressed_outside>(p_old, llam (x) => let
  val () = say("@old decompress gzip")
in
  case+ x of
  | ~$OU.DecompressedOutside(blob) => let val () = say("bytes") in $OU.blob_free_outside(blob) end
  | ~$OU.DecompressFailedOutside() => say("failed")
end) end

fn decompress_start (): void = let
  val @(uz, ub) = lit("http://localhost/gzip")
  val p = $OU.fetch_outside(ub, 21)
  val () = rel(uz, ub)
in $P.finish<$OU.fetched_outside>(p, llam (got) =>
  case+ got of
  | ~$OU.FetchedOutside(b) => let
      val m = $OU.blob_len_outside(b)
      val () = (if m > 0 then (if m <= 1048576 then decompress_all(b, m) else ()) else ())
    in $OU.blob_free_outside(b) end
  | ~$OU.NotFetchedOutside() => say("@decompress fetch failed")) end

implement main0 () = let
  val () = old_open_then_store()
  val () = open_case("@open 0", "picker", 0)
  val () = open_case("@open 1", "picker", 1)
  val () = open_case("@open 2", "picker", 2)
  val () = open_case("@open 3", "picker", 3)
  val () = open_case("@open 4", "picker", 4)
  val () = open_case("@open 5", "picker", 5)
  val () = open_case("@open nothing", "nothing", 0)
  val () = open_case("@open angry", "angry", 0)
  val () = old_open_case("@old open 1", 1)
  val () = old_open_case("@old open 5", 5)
  val () = $P.finish<$OU.opened_outside_answer>($OU.dropped_open_at_outside_answer(0), llam (a) => taken_open("@dropped 0", a))
in decompress_start() end
