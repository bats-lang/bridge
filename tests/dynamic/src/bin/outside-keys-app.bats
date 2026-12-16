#target wasm binary
#include "share/atspre_staload.hats"
#use array as A
#use promise as P
#use result as R
#use wasm.bats-packages.dev/bridge as B
staload OK = "wasm.bats-packages.dev/bridge/src/outside_keys.bats"
staload IDB = "wasm.bats-packages.dev/bridge/src/idb.bats"
staload DC = "wasm.bats-packages.dev/bridge/src/decompress.bats"
staload WI = "wasm.bats-packages.dev/bridge/src/window.bats"

(* The keys of bats-outside (bridge#341): the app lists them twice, one call
   after the other, and logs each answer as its constructor with the keys, the
   reason or the text it holds. check.mjs plays the database in each way it
   can answer (fake-indexeddb) *)

fn exact {n:pos | n < 256} (s: string n): [l:agz] $A.arr(byte, l, n) = let
  val n = g1u2i(string1_length(s))
  val a = $A.alloc<byte>(n)
  val () = $A.write_text(a, 0, $A.text_lit(s), n)
in a end

fn say {n:pos | n < 256} (line: string n): void = let
  val @(fz, b) = $A.freeze<byte>(exact(line))
  val () = $WI.log($WI.Info(), b, g1u2i(string1_length(line)))
  val () = $A.drop<byte>(fz, b)
in $A.free<byte>($A.thaw<byte>(fz)) end

(* The bytes of a blob as the next log line, and freed *)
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

fn taken_reason (r: $IDB.browser_reason): void =
  case+ r of
  | ~$IDB.Transient() => say("reason: transient")
  | ~$IDB.StorageBlocked() => say("reason: storage blocked")
  | ~$IDB.NewerVersion() => say("reason: newer version")
  | ~$IDB.Aborted() => say("reason: aborted")
  | ~$IDB.NoErrorGiven() => say("reason: no error given")
  | ~$IDB.BrowserUnexpected(text) => let val () = say("reason: unexpected") in say_blob(text) end

fn taken (a: $OK.outside_keys_answer): void =
  case+ a of
  | ~$OK.OutsideKeysFound(keys) => let val () = say("keys: found") in say_blob(keys) end
  | ~$OK.OutsideKeysAbsent() => say("keys: absent")
  | ~$OK.OutsideKeysEmpty() => say("keys: empty")
  | ~$OK.OutsideKeysNoDatabase(r) => let val () = say("keys: no database") in taken_reason(r) end
  | ~$OK.OutsideKeysReadFailed(r) => let val () = say("keys: read failed") in taken_reason(r) end
  | ~$OK.OutsideKeysUnfit(t) => let
      val () = say("keys: unfit key")
    in case+ t of ~$R.none() => say("text: none") | ~$R.some(text) => say_blob(text) end
  | ~$OK.OutsideKeysUnexpected(why, code) => let
      val () = (case+ why of
        | $IDB.UnknownCode() => say("keys: unexpected code")
        | $IDB.UnclaimedHandle() => say("keys: unexpected handle"))
    in
      if code = ~5 then say("code -5")
      else if code = ~11 then say("code -11")
      else if code = 4242 then say("code 4242")
      else say("code other")
    end

implement main0 () =
  $P.finish<$OK.outside_keys_answer>($OK.file_idb_list_keys_outside(), llam (a) => let
    val () = taken(a)
  in $P.finish<$OK.outside_keys_answer>($OK.file_idb_list_keys_outside(), llam (b) => let
      val () = taken(b)
    in say("done") end) end)
