(* outside -- bytes that came from outside the program, with the proof (keyword: outside read) *)

#include "share/atspre_staload.hats"
staload "./decompress.bats"
staload "./idb.bats"

#use array as A
#use promise as P
#use result as R

(* ============================================================
   Public API
   ============================================================ *)

(* OUTSIDE_READ(cs): the cells cs are bytes of an outside source, read whole
   by bridge's JS. The sources are a file the user picked or dropped, a file
   handed to the app from outside it (external_next_outside), the body of an
   http(s) GET, the browser's decompression of outside bytes, and JS's
   own copies of those (the second IndexedDB database, bats-outside). Bytes the
   program wrote never have it: file_store and decompress of a plain borrow,
   file_idb_get from kv, a page read, the clipboard, an event's payload and a
   value of idb_put keep their ordinary handles. The one place that makes the
   proof is this file's $UNSAFE region, below: the assumption that is tested
   (tests/dynamic/outside-store, outside-fetch-scheme and the book cases) is
   that JS wrote exactly len bytes from an outside table into the cells and
   nothing else. After barr_set the cells are others, so the proof is not
   theirs; a copy of an outside array (barr_copy) has the same cells, which
   are outside bytes, as they are. *)
#pub absprop OUTSIDE_READ(cs: $A.cells)

(* A file of n bytes from an outside source, held by JS in a table of its own
   until closed. Linear, like infile; no function turns an infile into one *)
#pub absvt@ype infile_outside(n:int) = @(int, int)

(* A blob of n bytes from an outside source, held by JS until freed *)
#pub absvtype dblob_outside(n:int) = ptr

(* What opening a picked or dropped file found: as opened, for an outside
   file. Linear: one no consumer takes is closed by promise's dispose *)
#pub datavtype opened_outside =
  | OpenedOutside of ([n:nat] infile_outside(n))
  | NotOpenedOutside
  | OpenFailedOutside

(* What decompress_outside gave: as decompressed *)
#pub datavtype decompressed_outside =
  | DecompressedOutside of ([n:nat] dblob_outside(n))
  | DecompressFailedOutside

(* What file_idb_get_outside found: as file_lookup *)
#pub datavtype file_lookup_outside =
  | FoundOutside of ([n:nat] infile_outside(n))
  | NotFoundOutside
  | LookupFailedOutside

(* What fetch_outside came to: the body of a GET whose final URL is http: or
   https:, or none (a URL of another scheme, a redirect to one, a network
   failure) *)
#pub datavtype fetched_outside =
  | FetchedOutside of ([n:nat] dblob_outside(n))
  | NotFetchedOutside

(* A file handed to the app from outside it, as external (external.bats) is,
   for an outside file (keyword: external outside): opened by the system with
   the installed app (launchQueue), shared with it (the share target, which the
   service worker keeps only from a navigation, so no fetch of the page writes
   it), or handed by the native app at a URL that bridge's JS fetches itself, so
   the program never names what is fetched. Linear: one no consumer takes is
   closed and its name freed by promise's dispose *)
#pub datavtype external_outside =
  | ExternalOutside of ([n:nat] infile_outside(n), $R.option([k:nat] dblob(k)))  (* the file, its name *)
  | ExternalStatusOutside of (int, $R.option([k:nat] dblob(k)))
      (* handed at a URL whose answer's status is not ok: the status, the name *)
  | ExternalRejectedOutside of ($R.option([k:nat] dblob(k)), $R.option([k:nat] dblob(k)))
      (* handed at a URL whose fetch was rejected: what with, the name *)
  | ExternalThrownOutside of ($R.option([k:nat] dblob(k)), $R.option([k:nat] dblob(k)))
      (* something threw (the body could not be read): what, the name *)
  | ExternalUnexpectedOutside of (Int, $R.option([k:nat] dblob(k)), $R.option([k:nat] dblob(k)))
      (* a code JS never gives, or a handle it did not hand out: the code, the
         text and the name JS kept, if any *)

(* The next file handed to the app, as external_next gives it, for an outside
   file. Both take from the one queue of files, in the order they came and the
   order they were asked for *)
#pub fun external_next_outside(): $P.promise(external_outside, $P.Chained)

(* What fetch_outside_answer came to, each outcome its own (keyword: outside
   answer, bridge#280). fetched_outside folds a refused scheme, a refused final
   URL, a network failure and a throw into NotFetchedOutside; this tells them
   apart. JS wrote each down as a code, and as text the thing it concerns (the
   scheme, the final URL, what the fetch was rejected with, what threw), none
   when JS could not write it down. Linear (the body, the text), so the
   consumer takes it apart with case+ ~; one nobody takes is freed by
   promise's dispose *)
#pub datavtype fetched_outside_answer =
  | FetchBodyOutside of ([n:nat] dblob_outside(n))                     (* a body, final URL http: or https: *)
  | FetchSchemeRefusedOutside of $R.option([n:nat] dblob(n))           (* the URL's scheme is not http: or https:, not fetched: the scheme *)
  | FetchFinalUrlRefusedOutside of $R.option([n:nat] dblob(n))         (* fetched, the final URL is empty or not http(s): that URL, body dropped *)
  | FetchNetworkFailedOutside of $R.option([n:nat] dblob(n))           (* the fetch was rejected: what with *)
  | FetchThrownOutside of $R.option([n:nat] dblob(n))                  (* the URL or the body could not be read: what threw *)
  | FetchUnexpectedOutside of (Int, $R.option([n:nat] dblob(n)))       (* a code JS never gives, or a handle it did not hand out *)

(* The open, decompress, store and read twins with every outcome their own (keyword:
   outside answer, bridge#280). opened_outside, decompressed_outside, stored (of
   idb.bats) and file_lookup_outside fold what failed into one constructor, and
   their JS swallowed a throw or never answered it. JS wrote each outcome down as a
   code, and as text the thing it concerns (what a reader, a stream, a database or
   a throw failed with), none when JS could not write it down. Linear (the file,
   the blob, the text), so the consumer takes each apart with case+ ~; one nobody
   takes is closed or freed by promise's dispose *)
#pub datavtype opened_outside_answer =
  | OpenFileOutside of ([n:nat] infile_outside(n))                     (* the file, read *)
  | OpenNoFileOutside                                                  (* no input with that id, or no file at that index *)
  | OpenReadFailedOutside of $R.option([n:nat] dblob(n))               (* the reader failed or was aborted: its error *)
  | OpenThrownOutside of $R.option([n:nat] dblob(n))                   (* something threw: what *)
  | OpenUnexpectedOutside of (Int, $R.option([n:nat] dblob(n)))        (* a code JS never gives, or a handle it did not hand out *)

#pub datavtype decompressed_outside_answer =
  | DecompressBytesOutside of ([n:nat] dblob_outside(n))               (* the bytes, decompressed *)
  | DecompressUnsupportedOutside of $R.option([n:nat] dblob(n))        (* the browser cannot: the format, or what refused it *)
  | DecompressRejectedOutside of $R.option([n:nat] dblob(n))           (* the stream rejected: the bytes are not that compression *)
  | DecompressThrownOutside of $R.option([n:nat] dblob(n))             (* something threw: what *)
  | DecompressUnexpectedOutside of (Int, $R.option([n:nat] dblob(n)))  (* a code JS never gives, or a handle it did not hand out *)

#pub datavtype stored_outside_answer =
  | StoreKeptOutside                                                   (* the write was kept *)
  | StoreNoDatabaseOutside of $R.option([n:nat] dblob(n))              (* bats-outside could not be opened: why *)
  | StoreAbortedOutside of $R.option([n:nat] dblob(n))                 (* the transaction aborted (it does when storage is full): its error *)
  | StoreThrownOutside of $R.option([n:nat] dblob(n))                  (* something threw: what *)
  | StoreUnexpectedOutside of (Int, $R.option([n:nat] dblob(n)))       (* a code JS never gives *)

#pub datavtype file_lookup_outside_answer =
  | LookupFileOutside of ([n:nat] infile_outside(n))                   (* the file stored under the key *)
  | LookupNothingOutside                                               (* nothing is stored there *)
  | LookupNoDatabaseOutside of $R.option([n:nat] dblob(n))             (* bats-outside could not be opened: why *)
  | LookupReadFailedOutside of $R.option([n:nat] dblob(n))             (* the request failed: its error *)
  | LookupThrownOutside of $R.option([n:nat] dblob(n))                 (* something threw: what *)
  | LookupUnexpectedOutside of (Int, $R.option([n:nat] dblob(n)))      (* a code JS never gives, or a handle it did not hand out *)

(* Reads file i of those picked in the file input with that id, as
   file_open_at does, for an outside file *)
#pub fun file_open_at_outside
  {li:agz}{ni:pos}
  (!$A.borrow(byte, li, ni), int ni, int): $P.promise(opened_outside, $P.Chained)

(* Reads file i of the last drop, as dropped_open_at does *)
#pub fun dropped_open_at_outside (int): $P.promise(opened_outside, $P.Chained)

(* file_open_at_outside and dropped_open_at_outside with every outcome its own:
   the same read. The old forms are kept as they were (the overlap rule) *)
#pub fun file_open_at_outside_answer
  {li:agz}{ni:pos}
  (!$A.borrow(byte, li, ni), int ni, int): $P.promise(opened_outside_answer, $P.Chained)

#pub fun dropped_open_at_outside_answer (int): $P.promise(opened_outside_answer, $P.Chained)

(* A GET with no request body and no headers set by the app. JS refuses a URL
   whose scheme is not http: or https: before it fetches, and gives nothing
   when Response.url (the final URL, after redirects) is empty or not http: or
   https:. A data: URL is the bytes themselves and a blob: URL can hold bytes
   the program stored, so neither counts. A response from the app's own origin
   does count: the proof says where the bytes came from, not who wrote them on
   the server. The body goes into the outside blob table *)
#pub fun fetch_outside
  {lb:agz}{n:pos}
  (!$A.borrow(byte, lb, n), int n): $P.promise(fetched_outside, $P.Chained)

(* fetch_outside with every outcome its own: the same GET, the same refusals
   (before the fetch and of the final URL), and the same body in the outside
   blob table. fetch_outside is kept as it was (the overlap rule), with its
   answer as it was *)
#pub fun fetch_outside_answer
  {lb:agz}{n:pos}
  (!$A.borrow(byte, lb, n), int n): $P.promise(fetched_outside_answer, $P.Chained)

(* The browser's decompression of outside bytes. The program chooses only the
   method, and Uncompressed passes the bytes through unchanged *)
#pub fun decompress_outside
  {lb:agz}{n:pos}{cs:$A.cells}
  (from: OUTSIDE_READ(cs) | data: !$A.cborrow(lb, n, cs), data_len: int n,
   method: compression): $P.promise(decompressed_outside, $P.Chained)

(* decompress_outside with every outcome its own: the same decompression of the
   same bytes. decompress_outside is kept as it was *)
#pub fun decompress_outside_answer
  {lb:agz}{n:pos}{cs:$A.cells}
  (from: OUTSIDE_READ(cs) | data: !$A.cborrow(lb, n, cs), data_len: int n,
   method: compression): $P.promise(decompressed_outside_answer, $P.Chained)

(* A file of outside bytes held by JS, from outside bytes in memory *)
#pub fun file_store_outside
  {l:agz}{n:pos}{cs:$A.cells}
  (from: OUTSIDE_READ(cs) | data: !$A.cborrow(l, n, cs), n: int n): infile_outside(n)

(* Stores f's bytes in the second IndexedDB database (bats-outside, version 1,
   one store files, opened by its own openOutsideDB), from the JS side. Only
   this writes it, so idb_put cannot forge an outside copy; the bats database
   and its version are unchanged *)
#pub fun file_idb_put_outside
  {lk:agz}{nk:pos}{n:nat}
  (key: !$A.borrow(byte, lk, nk), key_len: int nk, f: !infile_outside(n))
  : $P.promise(stored, $P.Chained)

#pub fun file_idb_get_outside
  {lk:agz}{nk:pos}
  (key: !$A.borrow(byte, lk, nk), key_len: int nk)
  : $P.promise(file_lookup_outside, $P.Chained)

#pub fun file_idb_delete_outside
  {lk:agz}{nk:pos}
  (key: !$A.borrow(byte, lk, nk), key_len: int nk)
  : $P.promise(stored, $P.Chained)

(* The three with every outcome their own: the same writes and the same read of
   the second database. The old forms are kept as they were *)
#pub fun file_idb_put_outside_answer
  {lk:agz}{nk:pos}{n:nat}
  (key: !$A.borrow(byte, lk, nk), key_len: int nk, f: !infile_outside(n))
  : $P.promise(stored_outside_answer, $P.Chained)

#pub fun file_idb_get_outside_answer
  {lk:agz}{nk:pos}
  (key: !$A.borrow(byte, lk, nk), key_len: int nk)
  : $P.promise(file_lookup_outside_answer, $P.Chained)

#pub fun file_idb_delete_outside_answer
  {lk:agz}{nk:pos}
  (key: !$A.borrow(byte, lk, nk), key_len: int nk)
  : $P.promise(stored_outside_answer, $P.Chained)

(* The operations an ordinary file has, for an outside one *)
#pub fun file_size_outside {n:nat} (f: !infile_outside(n)): int n

#pub fun file_close_outside {n:nat} (f: infile_outside(n)): void

(* The name the file had where it came from, as a blob; none when it has none *)
#pub fun file_name_outside {n:nat} (f: !infile_outside(n)): $R.option([k:nat] dblob(k))

#pub fun file_blob_url_outside
  {n:nat}{o,k:nat | o + k <= n; k > 0}{lm:agz}{nm:pos}
  (f: !infile_outside(n), file_offset: int o, len: int k,
   mime: !$A.borrow(byte, lm, nm), mime_len: int nm)
  : $R.option([u:nat] dblob(u))

(* out[0, len) := the file's bytes [file_offset, file_offset + len), with no
   proof about them *)
#pub fun file_read_plain_outside
  {n:nat}{o,k:nat | o + k <= n}{l:agz}{ow:addr}{m:pos | k <= m}
  (f: !infile_outside(n), file_offset: int o,
   out: !$A.arrx(byte, l, m, ow), len: int k): void

(* Reads the file's bytes [file_offset, file_offset + k) into a piece of an
   arena (or any arrx), lent as a barr whose cells are known to be the
   source's. Take the piece back with barr_to_arrx *)
#pub fun file_read_outside
  {n:nat}{f:nat}{k:pos | f + k <= n}{l:agz}{o:addr}
  (file: !infile_outside(n), offset: int f, out: $A.arrx(byte, l, k, o), len: int k)
  : [cs:$A.cells] (OUTSIDE_READ(cs), $A.CLEN(cs, k), $A.arrx_lent(l, k, o) | $A.barr(l, k, cs))

#pub fun blob_len_outside {n:nat} (b: !dblob_outside(n)): int n

#pub fun blob_free_outside {n:nat} (b: dblob_outside(n)): void

#pub fun blob_read_plain_outside
  {n:nat}{o,k:nat | o + k <= n}{l:agz}{ow:addr}{m:pos | k <= m}
  (b: !dblob_outside(n), blob_offset: int o,
   out: !$A.arrx(byte, l, m, ow), len: int k): void

(* The whole blob, as file_read_outside gives a file's bytes *)
#pub fun blob_read_outside
  {n:pos}{l:agz}{o:addr}
  (b: !dblob_outside(n), out: $A.arrx(byte, l, n, o), len: int n)
  : [cs:$A.cells] (OUTSIDE_READ(cs), $A.CLEN(cs, n), $A.arrx_lent(l, n, o) | $A.barr(l, n, cs))

(* ============================================================
   WASM implementation
   ============================================================ *)

#target wasm begin

$UNSAFE begin
%{
extern void bats_js_file_open_at_outside(void*, int, int, int);
extern void bats_js_dropped_open_at_outside(int, int);
extern int bats_js_file_claim_outside(int);
extern void bats_js_file_read_outside(int, int, int, void*);
extern void bats_js_file_close_outside(int);
extern int bats_js_file_store_outside(void*, int);
extern int bats_js_file_name_outside(int);
extern int bats_js_file_blob_url_outside(int, int, int, void*, int);
extern void bats_js_file_idb_put_outside(void*, int, int, int);
extern void bats_js_file_idb_get_outside(void*, int, int);
extern void bats_js_file_idb_delete_outside(void*, int, int);
extern void bats_js_decompress_outside(void*, int, int, int);
extern int bats_js_blob_claim_outside(int);
extern void bats_js_blob_read_outside(int, int, int, void*);
extern void bats_js_blob_free_outside(int);
extern void bats_js_fetch_outside(void*, int, int);
extern void bats_js_external_next_outside(int);
extern int bats_js_external_outside_name(int);
extern int bats_js_external_outside_text(int);
extern void bats_js_fetch_outside_answer(void*, int, int);
extern int bats_js_fetch_outside_answer_text(int);
extern void bats_js_file_open_at_outside_answer(void*, int, int, int);
extern void bats_js_dropped_open_at_outside_answer(int, int);
extern void bats_js_decompress_outside_answer(void*, int, int, int);
extern void bats_js_file_idb_put_outside_answer(void*, int, int, int);
extern void bats_js_file_idb_get_outside_answer(void*, int, int);
extern void bats_js_file_idb_delete_outside_answer(void*, int, int);
extern int bats_js_outside_answer_text(int);
%}
extern fun _bats_js_file_open_at_outside
  (id: ptr, id_len: int, i: int, resolver_id: int): void = "mac#bats_js_file_open_at_outside"
extern fun _bats_js_dropped_open_at_outside
  (i: int, resolver_id: int): void = "mac#bats_js_dropped_open_at_outside"
extern fun _bats_js_file_claim_outside
  (handle: int): [v:int] int v = "mac#bats_js_file_claim_outside"
extern fun _bats_js_file_read_outside
  (handle: int, file_offset: int, len: int, out: ptr): void = "mac#bats_js_file_read_outside"
extern fun _bats_js_file_close_outside
  (handle: int): void = "mac#bats_js_file_close_outside"
extern fun _bats_js_file_store_outside
  (data: ptr, len: int): int = "mac#bats_js_file_store_outside"
extern fun _bats_js_file_name_outside
  (handle: int): [v:int] int v = "mac#bats_js_file_name_outside"
extern fun _bats_js_file_blob_url_outside
  (handle: int, file_offset: int, len: int, mime: ptr, mime_len: int)
  : [v:int] int v = "mac#bats_js_file_blob_url_outside"
extern fun _bats_js_file_idb_put_outside
  (key: ptr, key_len: int, handle: int, resolver_id: int): void = "mac#bats_js_file_idb_put_outside"
extern fun _bats_js_file_idb_get_outside
  (key: ptr, key_len: int, resolver_id: int): void = "mac#bats_js_file_idb_get_outside"
extern fun _bats_js_file_idb_delete_outside
  (key: ptr, key_len: int, resolver_id: int): void = "mac#bats_js_file_idb_delete_outside"
extern fun _bats_js_decompress_outside
  (data: ptr, data_len: int, method: int, resolver_id: int): void = "mac#bats_js_decompress_outside"
extern fun _bats_js_blob_claim_outside
  (handle: int): [v:int] int v = "mac#bats_js_blob_claim_outside"
extern fun _bats_js_blob_read_outside
  (handle: int, blob_offset: int, len: int, out: ptr): void = "mac#bats_js_blob_read_outside"
extern fun _bats_js_blob_free_outside
  (handle: int): void = "mac#bats_js_blob_free_outside"
extern fun _bats_js_fetch_outside
  (url: ptr, url_len: int, resolver_id: int): void = "mac#bats_js_fetch_outside"
extern fun _bats_js_external_next_outside
  (resolver_id: int): void = "mac#bats_js_external_next_outside"
extern fun _bats_js_external_outside_name
  (resolver_id: int): int = "mac#bats_js_external_outside_name"
extern fun _bats_js_external_outside_text
  (resolver_id: int): int = "mac#bats_js_external_outside_text"
extern fun _bats_js_fetch_outside_answer
  (url: ptr, url_len: int, resolver_id: int): void = "mac#bats_js_fetch_outside_answer"
extern fun _bats_js_fetch_outside_answer_text
  (resolver_id: int): int = "mac#bats_js_fetch_outside_answer_text"
extern fun _bats_js_file_open_at_outside_answer
  (id: ptr, id_len: int, i: int, resolver_id: int): void = "mac#bats_js_file_open_at_outside_answer"
extern fun _bats_js_dropped_open_at_outside_answer
  (i: int, resolver_id: int): void = "mac#bats_js_dropped_open_at_outside_answer"
extern fun _bats_js_decompress_outside_answer
  (data: ptr, data_len: int, method: int, resolver_id: int): void = "mac#bats_js_decompress_outside_answer"
extern fun _bats_js_file_idb_put_outside_answer
  (key: ptr, key_len: int, handle: int, resolver_id: int): void = "mac#bats_js_file_idb_put_outside_answer"
extern fun _bats_js_file_idb_get_outside_answer
  (key: ptr, key_len: int, resolver_id: int): void = "mac#bats_js_file_idb_get_outside_answer"
extern fun _bats_js_file_idb_delete_outside_answer
  (key: ptr, key_len: int, resolver_id: int): void = "mac#bats_js_file_idb_delete_outside_answer"
extern fun _bats_js_outside_answer_text
  (resolver_id: int): int = "mac#bats_js_outside_answer_text"

(* The one place OUTSIDE_READ is made (keyword: outside read): the cells of an
   array JS has just written from an outside table *)
extern praxi outside_read_made {cs:$A.cells} (): OUTSIDE_READ(cs)

(* The JS handle and the size: flat, no cell to allocate *)
assume infile_outside(n) = @(int, int n)

datavtype outside_blob_rep(int) = {n:nat} OutsideBlobRep(n) of (int, int n)
assume dblob_outside(n) = outside_blob_rep(n)
end

(* A claimed outside file: JS's code is the handle (positive) and the size
   comes from the claim. A handle JS did not hand out is none *)
fn _claimed_file_outside (code: int): $R.option([n:nat] infile_outside(n)) = let
  val n = _bats_js_file_claim_outside(code)
in
  if n >= 0 then $R.some(@(code, n)) else $R.none()
end

fn _claimed_blob_outside (code: int): $R.option([n:nat] dblob_outside(n)) = let
  val n = _bats_js_blob_claim_outside(code)
in
  if n >= 0 then $R.some(OutsideBlobRep(code, n)) else $R.none()
end

(* The name or URL of an outside file is not an outside byte: an ordinary
   blob, claimed with the ordinary table *)
fn _claimed_blob (code: int): $R.option([n:nat] dblob(n)) =
  blob_claim($UNSAFE begin $UNSAFE.cast{blob_handle}(code) end)

(* JS's codes for an open: a file's handle (positive), 0 no such file,
   anything else (its -1) a read that failed. A handle JS did not hand out is
   a failure too *)
fn _opened_outside (code: Int): opened_outside =
  if code = 0 then NotOpenedOutside()
  else if code < 0 then OpenFailedOutside()
  else (case+ _claimed_file_outside(code) of
    | ~$R.some(f) => OpenedOutside(f)
    | ~$R.none() => OpenFailedOutside())

(* A file nobody took: closed *)
implement $P.dispose<opened_outside>(found) =
  case+ found of
  | ~OpenedOutside(f) => file_close_outside(f)
  | ~NotOpenedOutside() => ()
  | ~OpenFailedOutside() => ()

fn _opened_outside_promise (p: $P.promise(Int, $P.Pending)): $P.promise(opened_outside, $P.Chained) =
  $P.and_then<Int><opened_outside>(p, llam (code) => $P.ret<opened_outside>(_opened_outside(code)))

implement file_open_at_outside{li}{ni}(input_node_id, id_len, i) = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_file_open_at_outside(
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(input_node_id) end, id_len, i, id)
in _opened_outside_promise(p) end

implement dropped_open_at_outside(i) = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_dropped_open_at_outside(i, id)
in _opened_outside_promise(p) end

implement file_size_outside{n}(f) = f.1

implement file_close_outside{n}(f) = _bats_js_file_close_outside(f.0)

implement file_name_outside{n}(f) = _claimed_blob(_bats_js_file_name_outside(f.0))

implement file_blob_url_outside{n}{o,k}{lm}{nm}(f, file_offset, len, mime, mime_len) =
  _claimed_blob(_bats_js_file_blob_url_outside(f.0, file_offset, len,
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(mime) end, mime_len))

implement file_read_plain_outside{n}{o,k}{l}{ow}{m}(f, file_offset, out, len) =
  _bats_js_file_read_outside(f.0, file_offset, len,
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(out) end)

implement file_read_outside{n}{f}{k}{l}{o}(file, offset, out, len) = let
  val () = _bats_js_file_read_outside(file.0, offset, len,
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(out) end)
  val [cs:$A.cells] @(pfc, pflent | a) = $A.barr_of_arrx(out)
  prval pfo = outside_read_made{cs}()
in @(pfo, pfc, pflent | a) end

implement file_store_outside{l}{n}{cs}(pf | data, len) =
  @(_bats_js_file_store_outside(
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(data) end, len), len)

implement blob_len_outside{n}(b) = let
  val+ OutsideBlobRep(_, n) = b
in n end

implement blob_free_outside{n}(b) = let
  val+ ~OutsideBlobRep(h, _) = b
in _bats_js_blob_free_outside(h) end

implement blob_read_plain_outside{n}{o,k}{l}{ow}{m}(b, blob_offset, out, len) = let
  val+ OutsideBlobRep(h, _) = b
in
  _bats_js_blob_read_outside(h, blob_offset, len,
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(out) end)
end

implement blob_read_outside{n}{l}{o}(b, out, len) = let
  val+ OutsideBlobRep(h, _) = b
  val () = _bats_js_blob_read_outside(h, 0, len,
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(out) end)
  val [cs:$A.cells] @(pfc, pflent | a) = $A.barr_of_arrx(out)
  prval pfo = outside_read_made{cs}()
in @(pfo, pfc, pflent | a) end

(* JS's codes for a decompression: a blob's handle (positive), anything else
   (its 0) failed *)
fn _decompressed_outside (code: Int): decompressed_outside =
  if code <= 0 then DecompressFailedOutside()
  else (case+ _claimed_blob_outside(code) of
    | ~$R.some(blob) => DecompressedOutside(blob)
    | ~$R.none() => DecompressFailedOutside())

(* A result nobody took: its blob is freed *)
implement $P.dispose<decompressed_outside>(result) =
  case+ result of
  | ~DecompressedOutside(blob) => blob_free_outside(blob)
  | ~DecompressFailedOutside() => ()

(* The codes of decompress's methods: 0 stored, 1 gzip, 2 deflate, 8 raw deflate *)
fn _method_code (method: compression): int =
  case+ method of
  | Uncompressed() => 0
  | Gzip() => 1
  | Deflate() => 2
  | DeflateRaw() => 8

implement decompress_outside{lb}{n}{cs}(pf | data, data_len, method) = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_decompress_outside(
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(data) end,
    data_len, _method_code(method), id)
in $P.and_then<Int><decompressed_outside>(p, llam (code) =>
  $P.ret<decompressed_outside>(_decompressed_outside(code))) end

(* JS's codes for a fetch: a body's handle (positive), 0 none *)
fn _fetched_outside (code: Int): fetched_outside =
  if code <= 0 then NotFetchedOutside()
  else (case+ _claimed_blob_outside(code) of
    | ~$R.some(blob) => FetchedOutside(blob)
    | ~$R.none() => NotFetchedOutside())

(* A body nobody took: freed *)
implement $P.dispose<fetched_outside>(result) =
  case+ result of
  | ~FetchedOutside(blob) => blob_free_outside(blob)
  | ~NotFetchedOutside() => ()

implement fetch_outside{lb}{n}(url, url_len) = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_fetch_outside(
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(url) end, url_len, id)
in $P.and_then<Int><fetched_outside>(p, llam (code) =>
  $P.ret<fetched_outside>(_fetched_outside(code))) end

(* What JS wrote down about a call, as text: kept under the call's number, and
   none when it could not be written down. An ordinary blob, not an outside
   one: the scheme, the URL and an error's text are not outside bytes *)
fn _fetch_answer_text (resolver_id: int): $R.option([n:nat] dblob(n)) = let
  val handle = _bats_js_fetch_outside_answer_text(resolver_id)
in
  if handle <= 0 then $R.none() else _claimed_blob(handle)
end

fn _free_text (text: $R.option([n:nat] dblob(n))): void =
  case+ text of ~$R.some(blob) => blob_free(blob) | ~$R.none() => ()

(* JS's codes for a fetch answer: a body's handle (positive), 0 the scheme
   refused, -1 the final URL refused, -2 the fetch rejected, -3 something
   threw (the text of 0 to -3 kept by the call's number); any other is a code
   JS never gives. A handle JS did not hand out is one too *)
fn _fetched_outside_answer (code: Int, resolver_id: int): fetched_outside_answer =
  if code > 0 then (case+ _claimed_blob_outside(code) of
    | ~$R.some(blob) => FetchBodyOutside(blob)
    | ~$R.none() => FetchUnexpectedOutside(code, _fetch_answer_text(resolver_id)))
  else if code = 0 then FetchSchemeRefusedOutside(_fetch_answer_text(resolver_id))
  else if code = ~1 then FetchFinalUrlRefusedOutside(_fetch_answer_text(resolver_id))
  else if code = ~2 then FetchNetworkFailedOutside(_fetch_answer_text(resolver_id))
  else if code = ~3 then FetchThrownOutside(_fetch_answer_text(resolver_id))
  else FetchUnexpectedOutside(code, _fetch_answer_text(resolver_id))

(* An answer nobody took: its body or text freed *)
implement $P.dispose<fetched_outside_answer>(result) =
  case+ result of
  | ~FetchBodyOutside(blob) => blob_free_outside(blob)
  | ~FetchSchemeRefusedOutside(text) => _free_text(text)
  | ~FetchFinalUrlRefusedOutside(text) => _free_text(text)
  | ~FetchNetworkFailedOutside(text) => _free_text(text)
  | ~FetchThrownOutside(text) => _free_text(text)
  | ~FetchUnexpectedOutside(_, text) => _free_text(text)

implement fetch_outside_answer{lb}{n}(url, url_len) = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_fetch_outside_answer(
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(url) end, url_len, id)
in $P.and_then<Int><fetched_outside_answer>(p, llam (code) =>
  $P.ret<fetched_outside_answer>(_fetched_outside_answer(code, id))) end

(* JS's codes for a read: a file's handle (positive), 0 nothing there,
   anything else (its -1) unreadable. A handle JS did not hand out is
   unreadable too *)
fn _file_lookup_outside (code: Int): file_lookup_outside =
  if code = 0 then NotFoundOutside()
  else if code < 0 then LookupFailedOutside()
  else (case+ _claimed_file_outside(code) of
    | ~$R.some(f) => FoundOutside(f)
    | ~$R.none() => LookupFailedOutside())

(* A file nobody took: closed *)
implement $P.dispose<file_lookup_outside>(found) =
  case+ found of
  | ~FoundOutside(f) => file_close_outside(f)
  | ~NotFoundOutside() => ()
  | ~LookupFailedOutside() => ()

implement file_idb_put_outside{lk}{nk}{n}(key, key_len, f) = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_file_idb_put_outside(
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(key) end, key_len, f.0, id)
in stored_decode(p) end

implement file_idb_get_outside{lk}{nk}(key, key_len) = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_file_idb_get_outside(
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(key) end, key_len, id)
in $P.and_then<Int><file_lookup_outside>(p, llam (code) =>
  $P.ret<file_lookup_outside>(_file_lookup_outside(code))) end

implement file_idb_delete_outside{lk}{nk}(key, key_len) = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_file_idb_delete_outside(
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(key) end, key_len, id)
in stored_decode(p) end

(* A name or a text nobody took: freed *)
fn _name_free (name: $R.option([k:nat] dblob(k))): void =
  case+ name of
  | ~$R.some(b) => blob_free(b)
  | ~$R.none() => ()

(* A file nobody took: closed, its name and text freed *)
implement $P.dispose<external_outside>(found) =
  case+ found of
  | ~ExternalOutside(f, name) => let val () = file_close_outside(f) in _name_free(name) end
  | ~ExternalStatusOutside(_, name) => _name_free(name)
  | ~ExternalRejectedOutside(text, name) => let val () = _name_free(text) in _name_free(name) end
  | ~ExternalThrownOutside(text, name) => let val () = _name_free(text) in _name_free(name) end
  | ~ExternalUnexpectedOutside(_, text, name) => let val () = _name_free(text) in _name_free(name) end

(* What JS kept about a call (keyword: external outside), by the call's
   number: none when it kept nothing *)
fn _external_kept (handle: int): $R.option([k:nat] dblob(k)) =
  if handle <= 0 then $R.none() else _claimed_blob(handle)

fn _external_unexpected (code: Int, resolver_id: int): external_outside = let
  val text = _external_kept(_bats_js_external_outside_text(resolver_id))
in ExternalUnexpectedOutside(code, text, _external_kept(_bats_js_external_outside_name(resolver_id))) end

(* JS's codes: an outside file's handle (positive), -1 the fetch was rejected,
   -2 something threw, -1000 - s a status s (0 to 999) that is not ok; the
   name, and the text of -1 and -2, kept by the call's number. Any other code,
   and a handle JS did not hand out, is unexpected *)
fn _external_outside (code: Int, resolver_id: int): external_outside =
  if code > 0 then (case+ _claimed_file_outside(code) of
    | ~$R.some(f) => let
        val name = file_name_outside(f)
      in ExternalOutside(f, name) end
    | ~$R.none() => _external_unexpected(code, resolver_id))
  else if code = ~1 then let
      val text = _external_kept(_bats_js_external_outside_text(resolver_id))
    in ExternalRejectedOutside(text, _external_kept(_bats_js_external_outside_name(resolver_id))) end
  else if code = ~2 then let
      val text = _external_kept(_bats_js_external_outside_text(resolver_id))
    in ExternalThrownOutside(text, _external_kept(_bats_js_external_outside_name(resolver_id))) end
  else if code <= ~1000 then (if code >= ~1999
    then ExternalStatusOutside(~1000 - code, _external_kept(_bats_js_external_outside_name(resolver_id)))
    else _external_unexpected(code, resolver_id))
  else _external_unexpected(code, resolver_id)

implement external_next_outside() = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_external_next_outside(id)
in $P.and_then<Int><external_outside>(p, llam (code) =>
  $P.ret<external_outside>(_external_outside(code, id))) end

(* What JS wrote down about a call of the twins, as text (keyword: outside
   answer): kept under the call's number, none when it could not be written
   down. An ordinary blob, not an outside one: an error's text is no outside byte *)
fn _outside_answer_text (resolver_id: int): $R.option([n:nat] dblob(n)) = let
  val handle = _bats_js_outside_answer_text(resolver_id)
in
  if handle <= 0 then $R.none() else _claimed_blob(handle)
end

(* JS's codes for an open: a file's handle (positive), 0 no file, -1 the reader
   failed or was aborted, -2 something threw (the text of -1 and -2 kept by the
   call's number); any other is a code JS never gives. A handle JS did not hand
   out is one too *)
fn _opened_outside_answer (code: Int, resolver_id: int): opened_outside_answer =
  if code > 0 then (case+ _claimed_file_outside(code) of
    | ~$R.some(f) => OpenFileOutside(f)
    | ~$R.none() => OpenUnexpectedOutside(code, _outside_answer_text(resolver_id)))
  else if code = 0 then OpenNoFileOutside()
  else if code = ~1 then OpenReadFailedOutside(_outside_answer_text(resolver_id))
  else if code = ~2 then OpenThrownOutside(_outside_answer_text(resolver_id))
  else OpenUnexpectedOutside(code, _outside_answer_text(resolver_id))

(* An answer nobody took: its file closed, its text freed *)
implement $P.dispose<opened_outside_answer>(result) =
  case+ result of
  | ~OpenFileOutside(f) => file_close_outside(f)
  | ~OpenNoFileOutside() => ()
  | ~OpenReadFailedOutside(text) => _free_text(text)
  | ~OpenThrownOutside(text) => _free_text(text)
  | ~OpenUnexpectedOutside(_, text) => _free_text(text)

fn _opened_outside_answer_promise (p: $P.promise(Int, $P.Pending), id: int): $P.promise(opened_outside_answer, $P.Chained) =
  $P.and_then<Int><opened_outside_answer>(p, llam (code) =>
    $P.ret<opened_outside_answer>(_opened_outside_answer(code, id)))

implement file_open_at_outside_answer{li}{ni}(input_node_id, id_len, i) = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_file_open_at_outside_answer(
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(input_node_id) end, id_len, i, id)
in _opened_outside_answer_promise(p, id) end

implement dropped_open_at_outside_answer(i) = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_dropped_open_at_outside_answer(i, id)
in _opened_outside_answer_promise(p, id) end

(* JS's codes for a decompression: a blob's handle (positive), 0 the browser
   cannot, -1 the stream rejected, -2 something threw (the text of 0 to -2 kept
   by the call's number); any other is a code JS never gives. A handle JS did
   not hand out is one too *)
fn _decompressed_outside_answer (code: Int, resolver_id: int): decompressed_outside_answer =
  if code > 0 then (case+ _claimed_blob_outside(code) of
    | ~$R.some(blob) => DecompressBytesOutside(blob)
    | ~$R.none() => DecompressUnexpectedOutside(code, _outside_answer_text(resolver_id)))
  else if code = 0 then DecompressUnsupportedOutside(_outside_answer_text(resolver_id))
  else if code = ~1 then DecompressRejectedOutside(_outside_answer_text(resolver_id))
  else if code = ~2 then DecompressThrownOutside(_outside_answer_text(resolver_id))
  else DecompressUnexpectedOutside(code, _outside_answer_text(resolver_id))

(* An answer nobody took: its blob or text freed *)
implement $P.dispose<decompressed_outside_answer>(result) =
  case+ result of
  | ~DecompressBytesOutside(blob) => blob_free_outside(blob)
  | ~DecompressUnsupportedOutside(text) => _free_text(text)
  | ~DecompressRejectedOutside(text) => _free_text(text)
  | ~DecompressThrownOutside(text) => _free_text(text)
  | ~DecompressUnexpectedOutside(_, text) => _free_text(text)

implement decompress_outside_answer{lb}{n}{cs}(pf | data, data_len, method) = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_decompress_outside_answer(
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(data) end,
    data_len, _method_code(method), id)
in $P.and_then<Int><decompressed_outside_answer>(p, llam (code) =>
  $P.ret<decompressed_outside_answer>(_decompressed_outside_answer(code, id))) end

(* JS's codes for a write: 0 kept, -1 the database could not be opened, -2 the
   transaction aborted, -3 something threw (the text of -1 to -3 kept by the
   call's number); any other is a code JS never gives *)
fn _stored_outside_answer (code: Int, resolver_id: int): stored_outside_answer =
  if code = 0 then StoreKeptOutside()
  else if code = ~1 then StoreNoDatabaseOutside(_outside_answer_text(resolver_id))
  else if code = ~2 then StoreAbortedOutside(_outside_answer_text(resolver_id))
  else if code = ~3 then StoreThrownOutside(_outside_answer_text(resolver_id))
  else StoreUnexpectedOutside(code, _outside_answer_text(resolver_id))

(* An answer nobody took: its text freed *)
implement $P.dispose<stored_outside_answer>(result) =
  case+ result of
  | ~StoreKeptOutside() => ()
  | ~StoreNoDatabaseOutside(text) => _free_text(text)
  | ~StoreAbortedOutside(text) => _free_text(text)
  | ~StoreThrownOutside(text) => _free_text(text)
  | ~StoreUnexpectedOutside(_, text) => _free_text(text)

fn _stored_outside_answer_promise (p: $P.promise(Int, $P.Pending), id: int): $P.promise(stored_outside_answer, $P.Chained) =
  $P.and_then<Int><stored_outside_answer>(p, llam (code) =>
    $P.ret<stored_outside_answer>(_stored_outside_answer(code, id)))

implement file_idb_put_outside_answer{lk}{nk}{n}(key, key_len, f) = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_file_idb_put_outside_answer(
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(key) end, key_len, f.0, id)
in _stored_outside_answer_promise(p, id) end

implement file_idb_delete_outside_answer{lk}{nk}(key, key_len) = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_file_idb_delete_outside_answer(
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(key) end, key_len, id)
in _stored_outside_answer_promise(p, id) end

(* JS's codes for a read: a file's handle (positive), 0 nothing there, -1 the
   database could not be opened, -2 the request failed, -3 something threw (the
   text of -1 to -3 kept by the call's number); any other is a code JS never
   gives. A handle JS did not hand out is one too *)
fn _file_lookup_outside_answer (code: Int, resolver_id: int): file_lookup_outside_answer =
  if code > 0 then (case+ _claimed_file_outside(code) of
    | ~$R.some(f) => LookupFileOutside(f)
    | ~$R.none() => LookupUnexpectedOutside(code, _outside_answer_text(resolver_id)))
  else if code = 0 then LookupNothingOutside()
  else if code = ~1 then LookupNoDatabaseOutside(_outside_answer_text(resolver_id))
  else if code = ~2 then LookupReadFailedOutside(_outside_answer_text(resolver_id))
  else if code = ~3 then LookupThrownOutside(_outside_answer_text(resolver_id))
  else LookupUnexpectedOutside(code, _outside_answer_text(resolver_id))

(* An answer nobody took: its file closed, its text freed *)
implement $P.dispose<file_lookup_outside_answer>(result) =
  case+ result of
  | ~LookupFileOutside(f) => file_close_outside(f)
  | ~LookupNothingOutside() => ()
  | ~LookupNoDatabaseOutside(text) => _free_text(text)
  | ~LookupReadFailedOutside(text) => _free_text(text)
  | ~LookupThrownOutside(text) => _free_text(text)
  | ~LookupUnexpectedOutside(_, text) => _free_text(text)

implement file_idb_get_outside_answer{lk}{nk}(key, key_len) = let
  val @(p, r) = $P.create<Int>()
  val id = $P.stash(r)
  val () = _bats_js_file_idb_get_outside_answer(
    $UNSAFE begin $UNSAFE.castvwtp1{ptr}(key) end, key_len, id)
in $P.and_then<Int><file_lookup_outside_answer>(p, llam (code) =>
  $P.ret<file_lookup_outside_answer>(_file_lookup_outside_answer(code, id))) end

end (* #target wasm *)
