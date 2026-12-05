#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The media play forms have their own bounds, and the book forms keep theirs
   (the overlap rule, bridge#253): a builder with exactly 145499 bytes of room
   (147499 for the app) is enough for produce_bridge_media_play and
   produce_bridge_app_media_play, and produce_bridge_book still fits its 144499 *)
fn book_plain {n:nat | n + 144499 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 144499] $BU.builder(m)): void =
  $B.produce_bridge_book(b)

fn play_plain {n:nat | n + 145499 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 145499] $BU.builder(m)): void =
  $B.produce_bridge_media_play(b)

fn play_app {n:nat | n + 147499 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 147499] $BU.builder(m)): void =
  $B.produce_bridge_app_media_play(b, "app.wasm", "bats-root")
