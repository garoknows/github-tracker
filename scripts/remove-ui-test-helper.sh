#!/bin/bash
# Removes the UI test helper app from running iOS simulators.
#
# To run the UI tests, Xcode installs a helper app next to Tracker. It shows on the simulator's
# home screen as "UITestsForTrac…" with a blank icon and stays there after the tests. This script
# takes it off again. The iOS schemes run it after every test run; it can also be run by hand:
#
#   scripts/remove-ui-test-helper.sh              every running (booted) simulator
#   scripts/remove-ui-test-helper.sh <device ID>  one running simulator, by its ID
#
# It can remove exactly one thing: the app with the helper's bundle ID below. It takes no bundle ID
# from outside, touches no other app, no data of Tracker itself and no simulator that is shut down
# (the simulator tool can only uninstall from a running one, so a simulator that is shut down keeps
# the helper until it runs again).
# It never fails a test run: every problem is printed and the exit code stays 0, except for a
# wrong argument (2). Each call to the simulator tool is given up after a time limit, so a stuck
# simulator service can't hold a test run open.
#
# The schemes pass the ID of the simulator the tests ran on, so a test run on another simulator
# at the same time keeps its helper. Run by hand without an ID only when no UI tests are running.
set -u

HELPER="io.github.garoknows.tracker.uitests.xctrunner"
XCRUN="${XCRUN:-xcrun}"
ID_PATTERN='[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}'
# Seconds each call to the simulator tool may take.
LIMIT="${REMOVE_HELPER_LIMIT_SECONDS:-60}"
case "$LIMIT" in ''|*[!0-9]*) LIMIT=60 ;; esac

# limited <output file> <command…>: runs the command with its output in the file; gives up (exit
# 124) when it takes longer than the limit.
limited() {
  local out="$1"; shift
  "$@" > "$out" 2>/dev/null &
  local pid=$!
  ( sleep "$LIMIT"; kill "$pid" 2>/dev/null ) > /dev/null 2>&1 &
  local watchdog=$!
  local code=0
  wait "$pid" 2>/dev/null || code=$?
  if kill "$watchdog" 2>/dev/null; then wait "$watchdog" 2>/dev/null; else code=124; fi
  return "$code"
}

if [ $# -gt 1 ]; then
  echo "usage: $0 [simulator device ID]" >&2
  exit 2
fi

scratch="$(mktemp)"
trap 'rm -f "$scratch"' EXIT

if [ $# -eq 1 ]; then
  # The whole argument must be one device ID (bash's own match: no second line can slip through).
  if ! [[ "$1" =~ ^${ID_PATTERN}$ ]]; then
    echo "not a simulator device ID: nothing done" >&2
    exit 2
  fi
  devices="$1"
  named=1
else
  if ! limited "$scratch" "$XCRUN" simctl list devices booted; then
    echo "could not ask the simulator tool for running simulators: nothing removed"
    exit 0
  fi
  devices="$(grep -Eo "$ID_PATTERN" "$scratch" | sort -u)"
  named=0
fi

if [ -z "$devices" ]; then
  echo "no running simulator: nothing removed (a simulator that is shut down keeps the helper until it runs again)"
  exit 0
fi

removed=0
for device in $devices; do
  if ! limited "$scratch" "$XCRUN" simctl get_app_container "$device" "$HELPER"; then
    if [ "$named" -eq 1 ]; then
      echo "$device: the UI test helper is not installed, or this simulator is not running"
    else
      echo "$device: the UI test helper is not installed"
    fi
    continue
  fi
  if limited "$scratch" "$XCRUN" simctl uninstall "$device" "$HELPER"; then
    echo "$device: removed the UI test helper"
    removed=$((removed + 1))
  else
    echo "$device: could not remove the UI test helper"
  fi
done
echo "removed from $removed simulator(s)"
exit 0
