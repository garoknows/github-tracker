#!/bin/bash
# Checks scripts/hooks/pre-push: it runs the local check a clone has set up, blocks the push when
# that check fails or is missing, and refuses pushes to the main repository when no check is set.
# Uses a throwaway repository; nothing is pushed anywhere. Runs in CI.
# Usage: scripts/test-pre-push-hook.sh
set -uo pipefail
# Never touch a real repository: ignore any git folder or settings handed down by the caller.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
cd "$(dirname "$0")/.."
HOOK="$PWD/scripts/hooks/pre-push"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/pre-push-test.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
# The throwaway repository and the test's own files live in separate folders.
REPO="$WORK/repo"; OUT="$WORK/out"; CHECKS="$WORK/checks"
mkdir -p "$REPO" "$OUT" "$CHECKS"
git init -q "$REPO" || { echo "could not create the throwaway repository" >&2; exit 2; }

cat > "$CHECKS/passes.sh" <<EOF
#!/bin/bash
printf '%s\n' "\$*" > "$OUT/args"
cat > "$OUT/stdin"
exit 0
EOF
cat > "$CHECKS/fails.sh" <<EOF
#!/bin/bash
cat > /dev/null
echo "made-up check says no"
exit 7
EOF

MAIN_URL="https://github.com/garoknows/github-tracker.git"
FORK_URL="https://github.com/quillon-vex/github-tracker.git"
REF_LINE="refs/heads/topic 1111111111111111111111111111111111111111 refs/heads/topic 0000000000000000000000000000000000000000"
FAILED=0
CASES=0

# run_hook <url>: runs the hook inside the throwaway repository the way git does.
run_hook() {
  rm -f "$OUT/args" "$OUT/stdin"
  (cd "$REPO" && printf '%s\n' "$REF_LINE" | "$HOOK" origin "$1") > "$OUT/log" 2>&1
  echo $?
}
check() { # check <name> <condition...>
  CASES=$((CASES + 1))
  local name="$1"; shift
  if "$@"; then echo "ok: $name"; else echo "FAILED: $name" >&2; sed 's/^/    /' "$OUT/log" >&2; FAILED=$((FAILED + 1)); fi
}
is() { [ "$1" = "$2" ]; }
isnt() { [ "$1" != "$2" ]; }

# 1. No check set up, pushing to a fork: allowed.
git -C "$REPO" config --unset hooks.prepushScan 2>/dev/null
check "no check, fork: push allowed" is "$(run_hook "$FORK_URL")" 0

# 2. No check set up, pushing to the main repository: refused, with a reason.
RC="$(run_hook "$MAIN_URL")"
check "no check, main repository: push refused" isnt "$RC" 0
check "no check, main repository: says why" grep -q "hooks.prepushScan" "$OUT/log"
check "no check, main repository (no .git in the address): push refused" isnt "$(run_hook "${MAIN_URL%.git}")" 0
check "no check, main repository (ssh address): push refused" isnt "$(run_hook "git@github.com:garoknows/github-tracker.git")" 0
check "no check, main repository (capital letters): push refused" isnt "$(run_hook "https://github.com/GaroKnows/GitHub-Tracker.git")" 0
check "no check, main repository (trailing slash): push refused" isnt "$(run_hook "https://github.com/garoknows/github-tracker/")" 0
check "no check, main repository (ssh address with a port): push refused" isnt "$(run_hook "ssh://git@ssh.github.com:443/garoknows/github-tracker.git")" 0
check "no check, main repository (ssh host nickname): push refused" isnt "$(run_hook "git@gh-nickname:garoknows/github-tracker.git")" 0
check "no check, someone else's repository of the same name: push allowed" is "$(run_hook "git@github.com:quillon-vex/github-tracker.git")" 0
check "no check, a local folder: push allowed" is "$(run_hook "$WORK/some-folder/github-tracker.git")" 0
check "no check, a repository whose name only starts the same: push allowed" is "$(run_hook "https://github.com/garoknows/github-tracker-fork.git")" 0

# 3. A check that passes: push allowed, and the check got git's arguments and ref list.
git -C "$REPO" config hooks.prepushScan "$CHECKS/passes.sh"
check "passing check: push allowed" is "$(run_hook "$MAIN_URL")" 0
check "passing check: was really run, with the remote name and address" grep -q -x -- "--hook origin $MAIN_URL" "$OUT/args"
check "passing check: received git's list of refs" grep -q -x -- "$REF_LINE" "$OUT/stdin"

# 4. A check that fails: push blocked, also for a fork.
git -C "$REPO" config hooks.prepushScan "$CHECKS/fails.sh"
check "failing check: push blocked" isnt "$(run_hook "$MAIN_URL")" 0
check "failing check: push to a fork blocked too" isnt "$(run_hook "$FORK_URL")" 0

# 5. A check that is set up but missing: push blocked (never silently skipped).
git -C "$REPO" config hooks.prepushScan "$CHECKS/not-there.sh"
check "missing check file: push blocked" isnt "$(run_hook "$FORK_URL")" 0

if [ "$FAILED" -ne 0 ]; then echo "pre-push hook test: $FAILED of $CASES checks FAILED" >&2; exit 1; fi
echo "pre-push hook: $CASES checks OK"
