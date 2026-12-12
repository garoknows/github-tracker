#!/bin/bash
# Checks that no Apple Developer team ID is in this repository. The team ID belongs in a local
# settings file that git ignores (Config/Signing.xcconfig for Mac release signing,
# Config/Local.xcconfig for running the iPhone app on a real device), never in a tracked file.
#
# Two checks:
#  1. General, needs no ID (so it also runs in CI and in a fresh clone): no file git tracks or
#     would add gives DEVELOPMENT_TEAM or DevelopmentTeam a value (written with = or, as in
#     project.yml, with a colon). Empty, a $(VARIABLE) and the
#     placeholder YOURTEAMID are fine. This catches Xcode writing a team into the project file.
#  2. With the ID from the local files, when they exist: that exact text is in no tracked file,
#     no staged file, no new file git would add, and no earlier commit on any branch. The local
#     files themselves must be ignored.
#
# Prints file names and commit IDs only, never the team ID.
# The pre-push hook runs it; so does CI. Tested by scripts/test-check-no-team-id.sh.
#
#   scripts/check-no-team-id.sh [repository folder]     exit 0 clean, 1 found, 2 could not check
set -uo pipefail
ROOT="${1:-$(dirname "$0")/..}"
cd "$ROOT" 2>/dev/null || { echo "check-no-team-id: no folder at $ROOT" >&2; exit 2; }
[ "$(git rev-parse --is-inside-work-tree 2>/dev/null)" = "true" ] || { echo "check-no-team-id: not a git repository: $PWD" >&2; exit 2; }
cd "$(git rev-parse --show-toplevel)" || exit 2

status=0
found() { echo "FAIL: $1"; status=1; }

# 1. The general check.
SETTING='(DEVELOPMENT_TEAM|DevelopmentTeam)(\[[^]]*\])?[[:space:]]*[=:][[:space:]]*"?[A-Za-z0-9]'
ALLOWED='(DEVELOPMENT_TEAM|DevelopmentTeam)(\[[^]]*\])?[[:space:]]*[=:][[:space:]]*"?YOURTEAMID([^A-Za-z0-9]|$)'
general="$( { git grep --cached -hnE -e "$SETTING" 2>/dev/null; git grep --untracked -hnE -e "$SETTING" 2>/dev/null; } | grep -vE -e "$ALLOWED" | wc -l | tr -d ' ')"
if [ "$general" != "0" ]; then
  files="$( { git grep --cached -nE -e "$SETTING" 2>/dev/null; git grep --untracked -nE -e "$SETTING" 2>/dev/null; } | grep -vE -e "$ALLOWED" | cut -d: -f1 | sort -u | tr '\n' ' ')"
  found "a development team is written into: ${files}(the team belongs in an ignored local file, see Config/Local.xcconfig.example)"
fi

# 2. The exact ID from the ignored local files.
known=0
for file in Config/Signing.xcconfig Config/Local.xcconfig; do
  [ -f "$file" ] || continue
  ids="$(sed -nE 's/^[[:space:]]*DEVELOPMENT_TEAM(\[[^]]*\])?[[:space:]]*=[[:space:]]*([A-Z0-9]{10})[[:space:]]*(\/\/.*)?$/\2/p' "$file" | grep -vx YOURTEAMID | sort -u)"
  if [ -z "$ids" ]; then echo "note: no team ID in $file (nothing to look for from it)"; continue; fi
  if git ls-files --error-unmatch "$file" >/dev/null 2>&1; then found "$file holds a team ID and is tracked by git"; fi
  if ! git check-ignore -q "$file"; then found "$file holds a team ID and is not ignored by git"; fi
  for id in $ids; do
    known=$((known + 1))
    hits="$( { git grep --cached -lF -e "$id" 2>/dev/null; git grep --untracked -lF -e "$id" 2>/dev/null; } | sort -u | tr '\n' ' ')"
    [ -z "$hits" ] || found "the team ID from $file is in: $hits"
    commits="$(git log --all --format=%h -S"$id" 2>/dev/null | tr '\n' ' ')"
    [ -z "$commits" ] || found "the team ID from $file is in an earlier commit (added or removed in: ${commits}); it would be pushed with the history"
    echo "looked for the team ID from $file in tracked files, staged files, new files and every commit"
  done
done
[ "$known" -gt 0 ] || echo "note: no local settings file with a team ID here, so only the general check ran"

if [ "$status" -eq 0 ]; then echo "PASS: no Apple team ID in any tracked file"; fi
exit "$status"
