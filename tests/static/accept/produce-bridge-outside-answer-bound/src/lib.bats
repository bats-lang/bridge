#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The outside answer forms have their own bounds, and the media play forms keep
   theirs (the overlap rule, bridge#253): a builder with exactly 147349 bytes of
   room (149349 for the app) is enough for produce_bridge_outside_answer and
   produce_bridge_app_outside_answer, and produce_bridge_media_play still fits
   its 145499 *)
fn play_plain {n:nat | n + 145499 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 145499] $BU.builder(m)): void =
  $B.produce_bridge_media_play(b)

fn answer_plain {n:nat | n + 147349 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 147349] $BU.builder(m)): void =
  $B.produce_bridge_outside_answer(b)

fn answer_app {n:nat | n + 149349 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 149349] $BU.builder(m)): void =
  $B.produce_bridge_app_outside_answer(b, "app.wasm", "bats-root")
