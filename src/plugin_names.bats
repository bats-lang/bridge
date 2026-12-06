(* plugin_names -- no module of src/ names a Capacitor plugin but plugins.bats (keyword: plugin-names, bats-lang/bridge#296).

   The JS gets a plugin's name only from the table in plugins.bats (put_plugin_call writes
   capPlugin of the name between quotes), so no atom can use a plugin the native app does not install (pwa writes the
   app's package.json from the same table). The scan walks a directory for the .bats files
   other than plugins.bats and reports every line that has the call text (capPlugin, an open parenthesis and a single quote) as path:line:
   text. The text is looked for as the bytes it is, in code, comments and strings alike (the
   table writes it in a string, and a JS line of an atom is one). The tests at the end run it
   by `bats test`, from the package root: over src/, which must report nothing, and over
   tests/static/plugin-names, whose fixture must be refused. *)

#include "share/atspre_staload.hats"

#use array as A
#use result as R

(* Test code only: in the $UNITTEST block, so a dependent's build emits none of it and does not reach file (keyword: plugin-names) *)
$UNITTEST.run(native) begin

(* Stopgap for bats#726, removed when it lands: the scan reads files, so native only; a wasm check, a dependent's too, does not reach file (keyword: plugin-names) *)
#target native begin

#use file as F

fn ch (c: char): int = char2int0(c)

(* ============================================================
   The lines that name a plugin
   ============================================================ *)

(* whether the bytes of src from k are the call text, the quote written by its number, 39 *)
fn names_plugin_at {l:agz}{m:nat}{k:nat | k + 11 <= m} (src: !$A.arr(byte, l, m), k: int k): bool =
  byte2int0($A.get<byte>(src, k)) = ch('c')
  andalso byte2int0($A.get<byte>(src, k + 1)) = ch('a')
  andalso byte2int0($A.get<byte>(src, k + 2)) = ch('p')
  andalso byte2int0($A.get<byte>(src, k + 3)) = ch('P')
  andalso byte2int0($A.get<byte>(src, k + 4)) = ch('l')
  andalso byte2int0($A.get<byte>(src, k + 5)) = ch('u')
  andalso byte2int0($A.get<byte>(src, k + 6)) = ch('g')
  andalso byte2int0($A.get<byte>(src, k + 7)) = ch('i')
  andalso byte2int0($A.get<byte>(src, k + 8)) = ch('n')
  andalso byte2int0($A.get<byte>(src, k + 9)) = ch('\(')
  andalso byte2int0($A.get<byte>(src, k + 10)) = 39

(* whether the line src[ls, le) has the text at k or after *)
fun has_plugin_name {l:agz}{m:nat}{le:nat | le <= m}{k:nat | k <= le} .<le - k>.
  (src: !$A.arr(byte, l, m), le: int le, k: int k): bool =
  if k + 11 > le then false
  else if names_plugin_at(src, k) then true
  else has_plugin_name(src, le, k + 1)

fn is_blank (b: int): bool = b = 32 orelse (b >= 9 andalso b <= 13)

fun skip_blank {l:agz}{m:nat}{le:nat | le <= m}{i:nat | i <= le} .<le - i>.
  (kept: !$A.arr(byte, l, m), le: int le, i: int i): [r:nat | i <= r; r <= le] int r =
  if i >= le then i
  else if is_blank(byte2int0($A.get<byte>(kept, i))) then skip_blank(kept, le, i + 1)
  else i

fun trim_blank {l:agz}{m:nat}{s,e:nat | s <= e; e <= m} .<e - s>.
  (kept: !$A.arr(byte, l, m), s: int s, e: int e): [r:nat | s <= r; r <= e] int r =
  if e <= s then e
  else if is_blank(byte2int0($A.get<byte>(kept, e - 1))) then trim_blank(kept, s, e - 1)
  else e

fun print_kept {l:agz}{m:nat}{s,e:nat | s <= e; e <= m} .<e - s>.
  (kept: !$A.arr(byte, l, m), s: int s, e: int e): void =
  if s >= e then ()
  else let
    val () = print_char(int2char0(byte2int0($A.get<byte>(kept, s))))
  in print_kept(kept, s + 1, e) end

fun print_path {lp:agz}{np:nat}{i:nat | i <= np} .<np - i>.
  (path: !$A.borrow(byte, lp, np), np: int np, i: int i): void =
  if i >= np then ()
  else let
    val () = print_char(int2char0(byte2int0($A.read<byte>(path, i))))
  in print_path(path, np, i + 1) end

(* path:line: text, the line without the blanks around it, for a line that names a
   plugin; 1 when it did *)
fn report_line {lp:agz}{np:nat}{l:agz}{m:nat}{ls,le:nat | ls <= le; le <= m}
  (path: !$A.borrow(byte, lp, np), np: int np, kept: !$A.arr(byte, l, m),
   ls: int ls, le: int le, line: int): int =
  if has_plugin_name(kept, le, ls) then let
    val s = skip_blank(kept, le, ls)
    val e = trim_blank(kept, s, le)
    val () = print_path(path, np, 0)
    val () = print! (":", line, ": ")
    val () = print_kept(kept, s, e)
    val () = println! ()
  in 1 end
  else 0

(* The lines of kept[0, m), the line starting at ls and reached to i, numbered from line;
   the lines reported added to hits *)
fun scan_lines {lp:agz}{np:nat}{l:agz}{n:nat}{m:nat | m <= n}{ls,i:nat | ls <= i; i <= m} .<m - i>.
  (path: !$A.borrow(byte, lp, np), np: int np, kept: !$A.arr(byte, l, n), m: int m,
   ls: int ls, i: int i, line: int, hits: int): int =
  if i >= m then hits + report_line(path, np, kept, ls, m, line)
  else if byte2int0($A.get<byte>(kept, i)) = 10 then
    scan_lines(path, np, kept, m, i + 1, i + 1, line + 1, hits + report_line(path, np, kept, ls, i, line))
  else scan_lines(path, np, kept, m, ls, i + 1, line, hits)

(* ============================================================
   A file read whole
   ============================================================ *)

fun copy_bytes {ls:agz}{ns:pos}{ld:agz}{nd:pos}{j,m,at:nat | j <= m; m <= ns; at + m <= nd} .<m - j>.
  (src: !$A.arr(byte, ls, ns), dst: !$A.arr(byte, ld, nd), j: int j, m: int m, at: int at): void =
  if j >= m then ()
  else let
    val () = $A.set<byte>(dst, at + j, $A.get<byte>(src, j))
  in copy_bytes(src, dst, j + 1, m, at) end

fun load_chunks {ld:agz}{nd:pos}{lc:agz}{i:nat | i <= nd} .<nd - i>.
  (f: !$F.fd, dst: !$A.arr(byte, ld, nd), chunk: !$A.arr(byte, lc, 8192), nd: int nd, i: int i): bool =
  if i >= nd then true
  else (case+ $F.file_read(f, chunk, 8192) of
    | ~$R.err(_) => false
    | ~$R.ok(k) =>
      if k <= 0 then false
      else if i + k > nd then let
        val () = copy_bytes(chunk, dst, 0, nd - i, i)
      in load_chunks(f, dst, chunk, nd, nd) end
      else let
        val () = copy_bytes(chunk, dst, 0, k, i)
      in load_chunks(f, dst, chunk, nd, i + k) end)

datavtype blob =
  | blob_empty
  | blob_lost of string
  | {l:agz}{n:pos | n <= 1048576} blob_some of ($A.arr(byte, l, n), int n)

(* the whole file, at most a mebibyte, or why it is not had *)
fn load_file {lp:agz}{np:pos | np < 1048576} (path: !$A.borrow(byte, lp, np), np: int np): blob =
  case+ $F.file_size(path, np) of
  | ~$R.err(e) => blob_lost($F.io_error_text(e))
  | ~$R.ok(size) =>
    if size <= 0 then blob_empty()
    else if size > 1048576 then blob_lost("is longer than 1 MiB")
    else (case+ $F.file_open(path, np, $F.ReadOnly(), $F.OpenExisting(), 0) of
      | ~$R.err(e) => blob_lost($F.io_error_text(e))
      | ~$R.ok(f) => let
          val dst = $A.alloc<byte>(size)
          val chunk = $A.alloc<byte>(8192)
          val loaded = load_chunks(f, dst, chunk, size, 0)
          val () = $A.free<byte>(chunk)
          val () = $R.discard<int><$F.io_error>($F.file_close(f))
        in
          if loaded then blob_some(dst, size)
          else let val () = $A.free<byte>(dst) in blob_lost("ended before its size") end
        end)

(* path: why, for a file or directory the scan could not read; 1 *)
fn report_failure {lp:agz}{np:nat} (path: !$A.borrow(byte, lp, np), np: int np, why: string): int = let
  val () = print_path(path, np, 0)
  val () = println! (": ", why)
in 1 end

(* the lines of the file at path that name a plugin, reported; how many *)
fn scan_file {lp:agz}{np:pos | np < 1048576} (path: !$A.borrow(byte, lp, np), np: int np): int =
  case+ load_file(path, np) of
  | ~blob_empty() => 0
  | ~blob_lost(why) => report_failure(path, np, why)
  | ~blob_some(src, n) => let
      val hits = scan_lines(path, np, src, n, 0, 0, 1, 0)
      val () = $A.free<byte>(src)
    in hits end

(* ============================================================
   The tree: the .bats files under a directory, by name
   ============================================================ *)

(* the bytes of a text, as an array of its own *)
fun fill_text {l:agz}{n:pos}{i:nat | i <= n} .<n - i>.
  (a: !$A.arr(byte, l, n), t: $A.text(n), n: int n, i: int i): void =
  if i >= n then ()
  else let
    val () = $A.set<byte>(a, i, $A.text_get(t, i))
  in fill_text(a, t, n, i + 1) end

fn path_of_text {n:pos | n < 1048576} (t: $A.text(n), n: int n): [l:agz] $A.arr(byte, l, n) = let
  val a = $A.alloc<byte>(n)
  val () = fill_text(a, t, n, 0)
in a end

fun copy_borrowed {lp:agz}{np:nat}{ld:agz}{nd:nat | np <= nd}{j:nat | j <= np} .<np - j>.
  (src: !$A.borrow(byte, lp, np), dst: !$A.arr(byte, ld, nd), np: int np, j: int j): void =
  if j >= np then ()
  else let
    val () = $A.set<byte>(dst, j, $A.read<byte>(src, j))
  in copy_borrowed(src, dst, np, j + 1) end

(* whether the name is . or .. *)
fn is_dot_entry {ln:agz}{nl:nat | nl < 1024} (name: !$A.arr(byte, ln, 1024), nl: int nl): bool =
  if nl = 1 then byte2int0($A.get<byte>(name, 0)) = ch('.')
  else if nl = 2 then byte2int0($A.get<byte>(name, 0)) = ch('.') andalso byte2int0($A.get<byte>(name, 1)) = ch('.')
  else false

(* whether the name is plugins.bats, the one file that may name a plugin *)
fn is_plugins_bats {ln:agz}{nl:nat | nl < 1024} (name: !$A.arr(byte, ln, 1024), nl: int nl): bool =
  nl = 12
  andalso byte2int0($A.get<byte>(name, 0)) = ch('p')
  andalso byte2int0($A.get<byte>(name, 1)) = ch('l')
  andalso byte2int0($A.get<byte>(name, 2)) = ch('u')
  andalso byte2int0($A.get<byte>(name, 3)) = ch('g')
  andalso byte2int0($A.get<byte>(name, 4)) = ch('i')
  andalso byte2int0($A.get<byte>(name, 5)) = ch('n')
  andalso byte2int0($A.get<byte>(name, 6)) = ch('s')
  andalso byte2int0($A.get<byte>(name, 7)) = ch('.')
  andalso byte2int0($A.get<byte>(name, 8)) = ch('b')
  andalso byte2int0($A.get<byte>(name, 9)) = ch('a')
  andalso byte2int0($A.get<byte>(name, 10)) = ch('t')
  andalso byte2int0($A.get<byte>(name, 11)) = ch('s')

fn ends_with_bats {ln:agz}{nl:nat | nl < 1024} (name: !$A.arr(byte, ln, 1024), nl: int nl): bool =
  if nl < 5 then false
  else byte2int0($A.get<byte>(name, nl - 5)) = ch('.')
    andalso byte2int0($A.get<byte>(name, nl - 4)) = ch('b')
    andalso byte2int0($A.get<byte>(name, nl - 3)) = ch('a')
    andalso byte2int0($A.get<byte>(name, nl - 2)) = ch('t')
    andalso byte2int0($A.get<byte>(name, nl - 1)) = ch('s')

(* The .bats files but plugins.bats under the directory at path, in the order of their paths (a directory's
   entries come sorted by name, and a directory is entered where its name is), scanned; the
   lines reported and the entries that could not be read. A directory deeper than d more
   levels is one of those: the path of each level is 1024 bytes at most, so d bounds the
   length. *)
fun walk {lp:agz}{np:pos}{d:nat | np + 1024 * d <= 1000000} .<d, 1, 0>.
  (path: !$A.borrow(byte, lp, np), np: int np, d: int d, scan_it: bool): int =
  case+ $F.dir_read(path, np) of
  | ~$R.err(e) =>
    (case+ e of
     | $F.NotADirectory() => if scan_it then scan_file(path, np) else 0
     | _ => report_failure(path, np, $F.io_error_text(e)))
  | ~$R.ok(es) =>
    if d <= 0 then let
      val () = $F.entries_free(es)
    in report_failure(path, np, "is nested too deep") end
    else let
      val name = $A.alloc<byte>(1024)
      val hits = entries_loop(path, np, d, es, $F.entries_count(es), 0, name, 0)
      val () = $A.free<byte>(name)
      val () = $F.entries_free(es)
    in hits end

and entries_loop {lp:agz}{np:pos}{d:pos | np + 1024 * d <= 1000000}{k:nat}{i:nat | i <= k}{ln:agz} .<d, 0, k - i>.
  (path: !$A.borrow(byte, lp, np), np: int np, d: int d, es: !$F.entries(k), k: int k, i: int i,
   name: !$A.arr(byte, ln, 1024), hits: int): int =
  if i >= k then hits
  else let
    val nl = $F.entries_name(es, i, name, 1024)
    val here = visit_entry(path, np, d, name, nl)
  in entries_loop(path, np, d, es, k, i + 1, name, hits + here) end

and visit_entry {lp:agz}{np:pos}{d:pos | np + 1024 * d <= 1000000}{ln:agz}{nl:nat | nl < 1024} .<d, 0, 0>.
  (path: !$A.borrow(byte, lp, np), np: int np, d: int d, name: !$A.arr(byte, ln, 1024), nl: int nl): int =
  if is_dot_entry(name, nl) then 0
  else let
    val child_len = np + 1 + nl
    val child = $A.alloc<byte>(child_len)
    val () = copy_borrowed(path, child, np, 0)
    val () = $A.set<byte>(child, np, $A.text_get($A.text_lit("/"), 0))
    val () = copy_bytes(name, child, 0, nl, np + 1)
    val @(frozen, view) = $A.freeze<byte>(child)
    val hits = walk(view, child_len, d - 1, ends_with_bats(name, nl) andalso ~is_plugins_bats(name, nl))
    val () = $A.drop<byte>(frozen, view)
    val () = $A.free<byte>($A.thaw<byte>(frozen))
  in hits end

(* The path of a text: a directory is walked, a file is scanned as it is; a path that is
   missing is nothing to scan when missing_ok, a failure when not *)
fn scan_path {n:pos | n < 1000} (t: $A.text(n), n: int n, missing_ok: bool): int = let
  val p = path_of_text(t, n)
  val @(frozen, view) = $A.freeze<byte>(p)
  val hits = (if $F.file_exists(view, n) then walk(view, n, 64, true)
    else if missing_ok then 0
    else report_failure(view, n, "is missing")): int
  val () = $A.drop<byte>(frozen, view)
  val () = $A.free<byte>($A.thaw<byte>(frozen))
in hits end

end

(* Stopgap for bats#726, removed when it lands: the tests run natively only; a wasm check compiles this, which says it cannot scan (keyword: plugin-names) *)
#target wasm begin
fn scan_path {n:pos | n < 1000} (t: $A.text(n), n: int n, missing_ok: bool): int = ~1
end

(* ============================================================
   The tests
   ============================================================ *)

(* The fixture's atom names a plugin itself: the scan refuses it, with its one line *)
fn test_fixture_is_refused (): bool =
  scan_path($A.text_lit("tests/static/plugin-names"), 25, false) = 1

(* A path that is not there is a failure, not an empty tree *)
fn test_missing_directory_is_a_failure (): bool =
  scan_path($A.text_lit("tests/static/not-there"), 22, false) = 1

(* No module of src/ but plugins.bats names a plugin *)
fn test_no_module_names_a_plugin (): bool =
  scan_path($A.text_lit("src"), 3, false) = 0

end
