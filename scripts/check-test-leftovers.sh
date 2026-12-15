#!/bin/bash
# Fails when a test run left an app behind in the tests' temp folder.
#
# Several tests make a stand-in "Wiggleroom.app" in a temp folder. macOS registers any app it
# finds on the disk, so a leftover copy can show up as a duplicate widget. Every test deletes
# its folders when it ends; this check proves it after the whole run.
#
# Usage: scripts/check-test-leftovers.sh <the tests' temp folder>
# Exit:  0 nothing left, 1 an app was left behind, 2 the folder couldn't be checked.
set -uo pipefail
DIR="${1:-}"
if [ -z "$DIR" ]; then echo "check-test-leftovers: FAIL: no folder given. Usage: $0 <the tests' temp folder>"; exit 2; fi
if [ ! -d "$DIR" ]; then echo "check-test-leftovers: FAIL: the tests' temp folder doesn't exist, so nothing was checked"; exit 2; fi
# Paths are printed from the temp folder down, never the full path.
if ! cd "$DIR"; then echo "check-test-leftovers: FAIL: the tests' temp folder can't be opened, so nothing was checked"; exit 2; fi
LOOKED="$(find . -mindepth 1 2>/dev/null | wc -l | tr -d ' ')"
# find fails when it can't read a folder: then the check is incomplete, which is not a pass.
if ! APPS="$(find . -iname '*.app' -prune -print 2>/dev/null)"; then
  echo "check-test-leftovers: FAIL: part of the tests' temp folder couldn't be read, so the check is incomplete"; exit 2
fi
APPS="$(printf '%s' "$APPS" | sort)"
if [ -n "$APPS" ]; then
  COUNT="$(printf '%s\n' "$APPS" | wc -l | tr -d ' ')"
  echo "check-test-leftovers: FAIL: the tests left $COUNT app(s) behind in their temp folder ($LOOKED items looked at):"
  printf '%s\n' "$APPS" | sed 's|^\./|  |'
  exit 1
fi
echo "check-test-leftovers: ok, no app left behind ($LOOKED items looked at)"
