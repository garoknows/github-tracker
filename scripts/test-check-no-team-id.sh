#!/bin/bash
# Checks scripts/check-no-team-id.sh and the pre-push hook that runs it: an Apple team ID kept in
# an ignored local settings file is found when it gets into a tracked file, a staged file, a new
# file git would add, or an earlier commit; a team written straight into the project file is found
# even when no local file names one; and the ID itself is never printed.
# Uses throwaway repositories and a made-up ID; nothing is pushed anywhere. Runs in CI.
# Usage: scripts/test-check-no-team-id.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
cd "$(dirname "$0")/.."
CHECK="$PWD/scripts/check-no-team-id.sh"
HOOK="$PWD/scripts/hooks/pre-push"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/team-id-test.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
OUT="$WORK/out"; mkdir -p "$OUT"
# Made up: ten capitals and digits like a real team ID, and nobody's.
FAKE="QQ0FAKE0QQ"
OTHER="ZZ9MADEUP9"
FAILED=0
CASES=0
N=0

check() { # check <name> <condition...>
  CASES=$((CASES + 1))
  local name="$1"; shift
  if "$@"; then echo "ok: $name"; else echo "FAILED: $name" >&2; sed 's/^/    /' "$OUT/log" >&2; FAILED=$((FAILED + 1)); fi
}
is() { [ "$1" = "$2" ]; }
says() { grep -qF -- "$1" "$OUT/log"; }
silent_about() { ! grep -qF -- "$1" "$OUT/log"; }

# new_repo: a throwaway repository shaped like this one, with the made-up ID in its ignored local file.
new_repo() {
  N=$((N + 1)); REPO="$WORK/repo$N"
  mkdir -p "$REPO/Config" "$REPO/App.xcodeproj" "$REPO/scripts/hooks"
  git init -q "$REPO" || { echo "could not create the throwaway repository" >&2; exit 2; }
  git -C "$REPO" config user.name "made-up tester"; git -C "$REPO" config user.email "tester@invalid.example"
  printf 'Config/Signing.xcconfig\nConfig/Local.xcconfig\n' > "$REPO/.gitignore"
  printf 'DEVELOPMENT_TEAM =\n#include? "Signing.xcconfig"\n' > "$REPO/Config/Base.xcconfig"
  printf 'DEVELOPMENT_TEAM = YOURTEAMID\nGROUP = $(DEVELOPMENT_TEAM).example\n' > "$REPO/Config/Signing.xcconfig.example"
  printf '\t\t\t\tDevelopmentTeam = "";\n\t\t\t\tDEVELOPMENT_TEAM = "";\n\t\t\t\tDEVELOPMENT_TEAM = "$(TRACKER_TEAM)";\n' > "$REPO/App.xcodeproj/project.pbxproj"
  printf 'sed "s/YOURTEAMID/$TEAM_ID/" a > b\n' > "$REPO/release.yml"
  printf '// local only\nDEVELOPMENT_TEAM = %s\n' "$FAKE" > "$REPO/Config/Local.xcconfig"
  cp "$CHECK" "$REPO/scripts/check-no-team-id.sh"; cp "$HOOK" "$REPO/scripts/hooks/pre-push"
  git -C "$REPO" add -A; git -C "$REPO" commit -q -m "start"
}
run_check() { "$CHECK" "$REPO" > "$OUT/log" 2>&1; echo $?; }

# 1. A clean repository passes, and says which local files it took the ID from.
new_repo
check "a clean repository passes" is "$(run_check)" 0
check "it says it knew a team ID to look for" says "Config/Local.xcconfig"
check "it never prints the ID" silent_about "$FAKE"

# 2. No local file at all (CI, a fresh clone): still passes.
new_repo; rm "$REPO/Config/Local.xcconfig"
check "no local file: passes" is "$(run_check)" 0
check "no local file: says it only ran the general check" says "no local settings file"

# 3. The ID in a tracked, committed file.
new_repo
printf 'let team = "%s"\n' "$FAKE" > "$REPO/Notes.swift"; git -C "$REPO" add Notes.swift; git -C "$REPO" commit -q -m "oops"
check "the ID in a committed file fails" is "$(run_check)" 1
check "it names the file" says "Notes.swift"
check "it does not print the ID" silent_about "$FAKE"

# 4. Staged only.
new_repo
printf '%s\n' "$FAKE" > "$REPO/staged.txt"; git -C "$REPO" add staged.txt
check "the ID in a staged file fails" is "$(run_check)" 1
check "it names the staged file" says "staged.txt"

# 5. A new file git would add (not ignored, not yet added).
new_repo
printf '%s\n' "$FAKE" > "$REPO/new-file.txt"
check "the ID in a new file that isn't ignored fails" is "$(run_check)" 1
check "it names the new file" says "new-file.txt"

# 6. Committed once and taken out again: still in the history that gets pushed.
new_repo
printf '%s\n' "$FAKE" > "$REPO/gone.txt"; git -C "$REPO" add gone.txt; git -C "$REPO" commit -q -m "in"
git -C "$REPO" rm -q gone.txt; git -C "$REPO" commit -q -m "out"
check "the ID in an earlier commit fails" is "$(run_check)" 1
check "it says it is in the history" says "earlier commit"
check "it does not print the ID (history)" silent_about "$FAKE"

# 7. Xcode wrote a team into the project file; no local file names it.
new_repo; rm "$REPO/Config/Local.xcconfig"
printf '\t\t\t\tDEVELOPMENT_TEAM = %s;\n' "$OTHER" >> "$REPO/App.xcodeproj/project.pbxproj"
git -C "$REPO" commit -q -am "xcode"
check "a team written into the project file fails without any local file" is "$(run_check)" 1
check "it names the project file" says "App.xcodeproj/project.pbxproj"
check "it does not print that team either" silent_about "$OTHER"

# 8. The other spelling Xcode uses.
new_repo; rm "$REPO/Config/Local.xcconfig"
printf '\t\t\t\tDevelopmentTeam = %s;\n' "$OTHER" >> "$REPO/App.xcodeproj/project.pbxproj"
git -C "$REPO" commit -q -am "xcode"
check "DevelopmentTeam with a value fails" is "$(run_check)" 1

# 9. A quoted value, and one in an xcconfig with a condition.
new_repo; rm "$REPO/Config/Local.xcconfig"
printf 'DEVELOPMENT_TEAM[sdk=iphoneos*] = %s\n' "$OTHER" >> "$REPO/Config/Base.xcconfig"
git -C "$REPO" commit -q -am "conditional"
check "a team set under a condition fails" is "$(run_check)" 1
new_repo; rm "$REPO/Config/Local.xcconfig"
printf '\t\t\t\tDEVELOPMENT_TEAM = "%s";\n' "$OTHER" >> "$REPO/App.xcodeproj/project.pbxproj"
git -C "$REPO" commit -q -am "quoted"
check "a quoted team fails" is "$(run_check)" 1

# 9b. The project description (YAML) writes settings with a colon.
new_repo; rm "$REPO/Config/Local.xcconfig"
printf 'settings:\n  base:\n    DEVELOPMENT_TEAM: %s\n' "$OTHER" > "$REPO/project.yml"
git -C "$REPO" add project.yml; git -C "$REPO" commit -q -m "yaml"
check "a team in the YAML project description fails" is "$(run_check)" 1
check "it names the YAML file" says "project.yml"
new_repo; rm "$REPO/Config/Local.xcconfig"
printf 'settings:\n  base:\n    DEVELOPMENT_TEAM: ""\n    OTHER: $(DEVELOPMENT_TEAM).x\n' > "$REPO/project.yml"
git -C "$REPO" add project.yml; git -C "$REPO" commit -q -m "yaml empty"
check "an empty team in the YAML project description passes" is "$(run_check)" 0

# 10. The local file itself must be ignored.
new_repo
printf 'Config/Signing.xcconfig\n' > "$REPO/.gitignore"; git -C "$REPO" commit -q -am "ignore less"
check "a local file git would add fails" is "$(run_check)" 1
check "it says the file is not ignored" says "not ignored"
check "it does not print the ID (not ignored)" silent_about "$FAKE"

# 11. Both local files, two different IDs: each is looked for.
new_repo
printf 'DEVELOPMENT_TEAM = %s\n' "$OTHER" > "$REPO/Config/Signing.xcconfig"
printf 'x %s\n' "$OTHER" > "$REPO/second.txt"; git -C "$REPO" add second.txt; git -C "$REPO" commit -q -m "second"
check "the ID from the second local file is looked for too" is "$(run_check)" 1
check "it names that file" says "second.txt"

# 12. A local file whose team line is not a team ID (still the placeholder): told, not passed silently.
new_repo
printf 'DEVELOPMENT_TEAM = YOURTEAMID\n' > "$REPO/Config/Local.xcconfig"
check "a placeholder in the local file passes" is "$(run_check)" 0
check "it says no team ID was found there" says "no team ID in Config/Local.xcconfig"

# 13. Not a repository.
mkdir -p "$WORK/plain"
"$CHECK" "$WORK/plain" > "$OUT/log" 2>&1; code=$?
check "a folder that is not a repository is an error, not a pass" is "$code" 2

# 14. The pre-push hook runs the check and blocks the push.
new_repo
printf 'let team = "%s"\n' "$FAKE" > "$REPO/Notes.swift"; git -C "$REPO" add Notes.swift; git -C "$REPO" commit -q -m "oops"
(cd "$REPO" && printf 'refs/heads/t 1111111111111111111111111111111111111111 refs/heads/t 0000000000000000000000000000000000000000\n' | "$REPO/scripts/hooks/pre-push" origin "https://github.com/quillon-vex/github-tracker.git") > "$OUT/log" 2>&1; code=$?
check "the hook blocks a push when the ID is in a tracked file" is "$code" 1
check "the hook says why" says "team ID"
check "the hook does not print the ID" silent_about "$FAKE"
new_repo
(cd "$REPO" && printf 'refs/heads/t 1111111111111111111111111111111111111111 refs/heads/t 0000000000000000000000000000000000000000\n' | "$REPO/scripts/hooks/pre-push" origin "https://github.com/quillon-vex/github-tracker.git") > "$OUT/log" 2>&1; code=$?
check "the hook lets a clean push through" is "$code" 0

# 15. This repository itself.
"$CHECK" > "$OUT/log" 2>&1; code=$?
check "this repository passes" is "$code" 0

echo "$CASES checks, $FAILED failed"
[ "$FAILED" -eq 0 ]
