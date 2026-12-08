#!/bin/sh
# Dynamic tests. They depend on this checkout (uploaded to a scratch copy
# of the repository first). A test has a native binary `gen` that writes
# dist/pwa/ (bridge.js and app.wasm, with pwa) and a wasm binary `app` that
# drives the bridge; check.mjs runs the app in jsdom with the generated
# bridge.js and prints the resulting HTML, which must match the test's
# `expected` file exactly.
#
# The tests are the bins of ONE project, tests/dynamic itself
# (src/bin/<name>-gen.bats and <name>-app.bats), built once: every test
# depends on the same 65 modules, and a project of its own per test built
# them 43 times (bridge#310: 46 minutes). A test with a directory of its own
# (a bats.toml: idb, which is `unsafe = true`, and must not make the others
# so) is built there, as before. Each test runs in a directory of its own, with
# dist/debug/app.wasm the project's <name>-app.wasm.
#
# usage: tests/dynamic/run.sh <repository-dir>
#   (bats and node on PATH; npm ci run in tests/dynamic for jsdom)
set -eu
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
cp -R "$1" "$TMP/repo"
(cd "$ROOT" && bats upload --repository "$TMP/repo" >/dev/null)
# Keep only the archive just uploaded, so lock cannot pick a published
# version instead (an uncommitted checkout uploads as <version>dev1,
# which sorts below a release of the same commit).
PKG=$(sed -n 's/^name *= *"\(.*\)"/\1/p' "$ROOT/bats.toml" | head -1)
NEW=$(ls -t "$TMP/repo/$PKG"/*.bats | head -1)
for a in "$TMP/repo/$PKG"/*.bats; do
  [ "$a" = "$NEW" ] || rm -f "$a" "$a.sha256"
done

# A test that hangs must fail, not stall CI. `timeout` is GNU coreutils;
# where it is missing the programs run without a limit.
LIMIT=""
if command -v timeout >/dev/null 2>&1; then LIMIT="timeout 300"; fi

# The project's one build. --dev: the checkout uploads as a dev version,
# which bats lock skips without it (as the Rust bats does).
B="$TMP/project"
mkdir "$B"
cp -R "$ROOT/tests/dynamic/bats.toml" "$ROOT/tests/dynamic/src" "$B/"
if ! (cd "$B" && bats lock --dev --repository "$TMP/repo" && bats build --only debug --repository "$TMP/repo") > "$TMP/project.log" 2>&1; then
  echo "FAIL build"; grep -E 'error|Error|FAIL' "$TMP/project.log" | head -20; exit 1
fi

fail=0
for d in "$ROOT"/tests/dynamic/*/; do
  [ -f "$d/check.mjs" ] || continue
  n=$(basename "$d"); w="$TMP/w-$n"
  cp -R "$d" "$w"
  ln -s "$ROOT/tests/dynamic/node_modules" "$w/node_modules"
  if [ -f "$d/bats.toml" ]; then
    gen=./dist/debug/gen
    (cd "$w" && bats lock --dev --repository "$TMP/repo" && bats build --only debug --repository "$TMP/repo") > "$TMP/$n.log" 2>&1 || true
  else
    gen="$B/dist/debug/$n-gen"
    mkdir -p "$w/dist/debug"
    # a test with no wasm app (the service worker's) has none. A copy, not a
    # link: pwa reads the file's size from the link itself
    if [ -f "$B/dist/debug/$n-app.wasm" ]; then
      cp "$B/dist/debug/$n-app.wasm" "$w/dist/debug/app.wasm"
    fi
    : > "$TMP/$n.log"
  fi
  if (cd "$w" && $LIMIT "$gen" && $LIMIT node check.mjs) > "$TMP/$n.out" 2>&1 \
     && diff -u "$d/expected" "$TMP/$n.out"; then
    echo "ok   $n"
  else
    echo "FAIL $n"; cat "$TMP/$n.log" "$TMP/$n.out" 2>/dev/null | grep -E 'error|Error|FAIL' | head -10; fail=1
  fi
done
exit $fail
