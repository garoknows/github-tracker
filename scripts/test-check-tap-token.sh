#!/bin/bash
# Checks scripts/check-tap-token.sh with a pretend `gh` and `git` (no network, no real token):
# an accepted token, a rejected one (401), one that can read but not push, one that can't see the
# tap, a missing one, and that the token never shows up in the output. Runs in CI.
# Usage: scripts/test-check-tap-token.sh
set -uo pipefail
# Never touch a real repository: ignore any git folder or settings handed down by the caller.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
cd "$(dirname "$0")/.."
SCRIPT="$PWD/scripts/check-tap-token.sh"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/tap-token-test.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
BIN="$WORK/bin"; OUT="$WORK/out"
mkdir -p "$BIN" "$OUT"
TOKEN="made-up-tap-token-plum-47"
REAL_GIT="$(command -v git)"

# Pretend gh: answers by scenario and writes down what it was asked and whether it had the token.
cat > "$BIN/gh" <<EOF
#!/bin/bash
echo "gh \$* | token=\$([ "\${GH_TOKEN:-}" = "$TOKEN" ] && echo yes || echo no)" >> "$OUT/calls"
case "\$1 \$2" in
  "api repos/garoknows/homebrew-tap")
    case "\$SCENARIO" in
      rejected) echo "gh: Bad credentials (HTTP 401)" >&2; exit 1 ;;
      hidden)   echo "gh: Not Found (HTTP 404)" >&2; exit 1 ;;
      leaky)    echo "gh: something odd happened with $TOKEN (HTTP 500)" >&2; exit 1 ;;
      *)        echo "garoknows/homebrew-tap"; exit 0 ;;
    esac ;;
  "auth setup-git") exit 0 ;;
esac
echo "pretend gh: unexpected call: \$*" >&2; exit 64
EOF
# Pretend git: clone makes a small local repository, push answers by scenario, the rest is real git.
cat > "$BIN/git" <<EOF
#!/bin/bash
sub=""; skip=0
for a in "\$@"; do
  if [ \$skip = 1 ]; then skip=0; continue; fi
  case "\$a" in -C|-c) skip=1 ;; -*) ;; *) sub="\$a"; break ;; esac
done
case "\$sub" in
  clone)
    echo "git \$*" >> "$OUT/calls"
    dir="\${@: -1}"
    "$REAL_GIT" init -q -b main "\$dir" && "$REAL_GIT" -C "\$dir" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m first
    exit \$? ;;
  push)
    echo "git \$*" >> "$OUT/calls"
    if [ "\$SCENARIO" = readonly ]; then
      echo "remote: Permission to garoknows/homebrew-tap.git denied to quillon-vex." >&2
      echo "fatal: unable to access 'https://github.com/garoknows/homebrew-tap.git/': The requested URL returned error: 403" >&2
      exit 128
    fi
    if [ "\$SCENARIO" = leakygit ]; then echo "fatal: could not use $TOKEN for 'https://github.com'" >&2; exit 128; fi
    echo "Everything up-to-date"; exit 0 ;;
esac
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$BIN/gh" "$BIN/git"

FAILED=0; CASES=0
run() { # run <scenario> [token]: runs the script, leaves its output in $OUT/log, prints the exit code
  rm -f "$OUT/calls"; : > "$OUT/calls"
  if [ "$#" -ge 2 ]; then
    PATH="$BIN:$PATH" SCENARIO="$1" TAP_TOKEN="$2" "$SCRIPT" > "$OUT/log" 2>&1
  else
    (unset TAP_TOKEN; PATH="$BIN:$PATH" SCENARIO="$1" "$SCRIPT") > "$OUT/log" 2>&1
  fi
  echo $?
}
check() { # check <name> <condition...>
  CASES=$((CASES + 1))
  local name="$1"; shift
  if "$@"; then echo "ok: $name"; else
    echo "FAILED: $name" >&2; sed 's/^/    log: /' "$OUT/log" >&2; sed 's/^/    call: /' "$OUT/calls" >&2; FAILED=$((FAILED + 1))
  fi
}
is() { [ "$1" = "$2" ]; }
isnt() { [ "$1" != "$2" ]; }
has() { grep -q -- "$1" "$2"; }
hasnt() { ! grep -q -- "$1" "$2"; }

# Accepted token: passes, having asked GitHub with the token and tried a push that changes nothing.
RC="$(run accepted "$TOKEN")"
check "accepted: passes" is "$RC" 0
check "accepted: read the tap with the token" has "^gh api repos/garoknows/homebrew-tap.*token=yes" "$OUT/calls"
check "accepted: tried a push" has "^git .*push" "$OUT/calls"
check "accepted: the push was a dry run" has "^git .*push.*--dry-run" "$OUT/calls"
check "accepted: says so" has "can read and push" "$OUT/log"
check "accepted: token not printed" hasnt "$TOKEN" "$OUT/log"

# Rejected token (401): fails with a plain reason, and stops before any git work.
RC="$(run rejected "$TOKEN")"
check "rejected (401): fails" isnt "$RC" 0
check "rejected (401): says GitHub rejected it" has "rejected" "$OUT/log"
check "rejected (401): names the secret" has "HOMEBREW_TAP_TOKEN" "$OUT/log"
check "rejected (401): no push tried" hasnt "push" "$OUT/calls"
check "rejected (401): token not printed" hasnt "$TOKEN" "$OUT/log"

# Token that can read but not push: fails, and says it's about write access.
RC="$(run readonly "$TOKEN")"
check "read-only: fails" isnt "$RC" 0
check "read-only: says it can't push" has "can't push" "$OUT/log"
check "read-only: token not printed" hasnt "$TOKEN" "$OUT/log"

# Token that can't see the tap at all.
RC="$(run hidden "$TOKEN")"
check "can't see the tap: fails" isnt "$RC" 0
check "can't see the tap: says it couldn't read it" has "couldn't read" "$OUT/log"
check "can't see the tap: not blamed on a rejected token" hasnt "rejected" "$OUT/log"

# An error message that happens to contain the token is scrubbed.
RC="$(run leaky "$TOKEN")"
check "error text containing the token: fails" isnt "$RC" 0
check "error text containing the token: token not printed" hasnt "$TOKEN" "$OUT/log"

# The same for an error from git.
RC="$(run leakygit "$TOKEN")"
check "git error containing the token: fails" isnt "$RC" 0
check "git error containing the token: token not printed" hasnt "$TOKEN" "$OUT/log"
check "git error containing the token: the rest of git's answer is shown" has "could not use" "$OUT/log"

# Missing or empty token: fails loudly, and nothing is called.
RC="$(run accepted)"
check "missing: fails" isnt "$RC" 0
check "missing: names the secret" has "HOMEBREW_TAP_TOKEN" "$OUT/log"
check "missing: GitHub never called" is "$(wc -l < "$OUT/calls" | tr -d ' ')" 0
check "empty: fails" isnt "$(run accepted "")" 0

if [ "$FAILED" -ne 0 ]; then echo "check-tap-token test: $FAILED of $CASES checks FAILED" >&2; exit 1; fi
echo "check-tap-token.sh: $CASES checks OK"
