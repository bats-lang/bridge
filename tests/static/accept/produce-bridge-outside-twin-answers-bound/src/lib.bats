#include "share/atspre_staload.hats"
#use array as A
#use builder as BU
#use wasm.bats-packages.dev/bridge as B

(* The outside twin answer forms have their own bounds, and the outside answer
   forms keep theirs (the overlap rule, bridge#253): a builder with exactly 153599
   bytes of room (155599 for the app) is enough for
   produce_bridge_outside_twin_answers and produce_bridge_app_outside_twin_answers,
   and produce_bridge_outside_answer still fits its 147349 *)
fn answer_plain {n:nat | n + 147349 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 147349] $BU.builder(m)): void =
  $B.produce_bridge_outside_answer(b)

fn twin_plain {n:nat | n + 153599 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 153599] $BU.builder(m)): void =
  $B.produce_bridge_outside_twin_answers(b)

fn twin_app {n:nat | n + 155599 <= $BU.BUILDER_CAP}
  (b: !$BU.builder(n) >> [m:nat | n <= m; m <= n + 155599] $BU.builder(m)): void =
  $B.produce_bridge_app_outside_twin_answers(b, "app.wasm", "bats-root")
