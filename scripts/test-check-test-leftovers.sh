#!/bin/bash
# Checks scripts/check-test-leftovers.sh on made-up folders: it passes a clean folder, fails on
# a leftover app at any depth, and never passes when it couldn't look.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CHECK="$ROOT/scripts/check-test-leftovers.sh"
T="$(mktemp -d "${TMPDIR:-/tmp}/leftover-test.XXXXXX")" || { echo "FAIL: no scratch folder"; exit 1; }
trap 'chmod -R u+rwx "$T" 2>/dev/null; rm -rf "$T"' EXIT
FAILED=0
expect() {   # expect <exit code> <what> <folder...>
  local want="$1" what="$2"; shift 2
  local out code
  out="$("$CHECK" "$@" 2>&1)"; code=$?
  if [ "$code" != "$want" ]; then echo "FAIL: $what: exit $code, expected $want"; echo "$out" | sed 's/^/    /'; FAILED=1; fi
  LAST="$out"
}

mkdir -p "$T/clean/wiggleroom-tests-zz-invented/Library" && : > "$T/clean/wiggleroom-tests-zz-invented/Library/usage.json"
expect 0 "a folder with no app" "$T/clean"
case "$LAST" in *"ok, no app left behind (3 items looked at)"*) ;; *) echo "FAIL: the clean result doesn't say what it looked at: $LAST"; FAILED=1 ;; esac

mkdir -p "$T/empty"
expect 0 "an empty folder" "$T/empty"

mkdir -p "$T/top/wiggleroom-tests-zz-invented/Wiggleroom.app/Contents/MacOS"
expect 1 "a leftover Wiggleroom.app" "$T/top"
case "$LAST" in *"left 1 app(s) behind"*"wiggleroom-tests-zz-invented/Wiggleroom.app"*) ;; *) echo "FAIL: the leftover isn't named: $LAST"; FAILED=1 ;; esac
case "$LAST" in *"$T"*) echo "FAIL: the result prints the full path"; FAILED=1 ;; esac

mkdir -p "$T/deep/wr-e2e-zz-invented/a/b/c/Headroom.app" "$T/deep/wiggleroom-tests-zz-invented/Fake.app"
expect 1 "leftover apps under other names, one of them deep down" "$T/deep"
case "$LAST" in *"left 2 app(s) behind"*) ;; *) echo "FAIL: expected 2 leftovers: $LAST"; FAILED=1 ;; esac

# An app inside an app counts once (the outer one).
mkdir -p "$T/nested/Wiggleroom.app/Contents/PlugIns/Widgets.app"
expect 1 "an app inside an app" "$T/nested"
case "$LAST" in *"left 1 app(s) behind"*) ;; *) echo "FAIL: expected 1 leftover: $LAST"; FAILED=1 ;; esac

# A plain file whose name only contains ".app" is not an app.
mkdir -p "$T/lookalike" && : > "$T/lookalike/notes.application.txt"
expect 0 "a file that only looks like one" "$T/lookalike"

# From the review: the name in capitals is still an app.
mkdir -p "$T/capitals/wiggleroom-tests-zz-invented/ZZ-INVENTED.APP"
expect 1 "an app with its ending in capitals" "$T/capitals"

# From the review: a folder the check can't look into is not a pass.
mkdir -p "$T/closed/wiggleroom-tests-zz-invented/inner/Wiggleroom.app"
chmod 000 "$T/closed/wiggleroom-tests-zz-invented/inner"
expect 2 "a folder that can't be read" "$T/closed"
case "$LAST" in *"couldn't be read"*) ;; *) echo "FAIL: the result doesn't say a folder couldn't be read: $LAST"; FAILED=1 ;; esac
chmod 700 "$T/closed/wiggleroom-tests-zz-invented/inner"

expect 2 "a folder that doesn't exist" "$T/zz-invented-missing"
expect 2 "no folder given"
: > "$T/a-file"
expect 2 "a file in place of the folder" "$T/a-file"

[ "$FAILED" = 0 ] || exit 1
echo "check-test-leftovers.sh: ok"
