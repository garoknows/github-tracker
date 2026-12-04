#!/bin/bash
# Checks scripts/publish-cask.sh with a pretend `gh` and `git` (no network, no real token): a normal
# update, a re-run when the cask is already current, a checksum that doesn't match the published
# release, a missing release, a missing token, a cask that is already newer and a failed push.
# Runs in CI. Usage: scripts/test-publish-cask.sh
set -uo pipefail
# Never touch a real repository: ignore any git folder or settings handed down by the caller.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
cd "$(dirname "$0")/.."
ROOT="$PWD"
SCRIPT="$ROOT/scripts/publish-cask.sh"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/publish-cask-test.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
BIN="$WORK/bin"; OUT="$WORK/out"
mkdir -p "$BIN" "$OUT"
TAP_TOKEN_VALUE="made-up-tap-token-plum-47"
RELEASE_TOKEN_VALUE="made-up-release-token-kiwi-83"
REAL_GIT="$(command -v git)"
VERSION="9.8.7"
SHA="$(printf '%064d' 7 | tr 0 a)"
OTHER_SHA="$(printf '%064d' 3 | tr 0 b)"

# Pretend gh. `release download` writes a SHA256SUMS.txt (by scenario) into the --dir folder.
cat > "$BIN/gh" <<EOF
#!/bin/bash
who=other
[ "\${GH_TOKEN:-}" = "$TAP_TOKEN_VALUE" ] && who=tap
[ "\${GH_TOKEN:-}" = "$RELEASE_TOKEN_VALUE" ] && who=release
echo "gh \$* | token=\$who" >> "$OUT/calls"
case "\$1 \$2" in
  "release download")
    [ "\$SCENARIO" = norelease ] && { echo "release not found" >&2; exit 1; }
    dir=""; prev=""
    for a in "\$@"; do [ "\$prev" = "--dir" ] && dir="\$a"; prev="\$a"; done
    mkdir -p "\$dir"
    published="$SHA"; [ "\$SCENARIO" = mismatch ] && published="$OTHER_SHA"
    { [ "\$SCENARIO" = nodmgline ] || echo "\$published  Tracker-for-GitHub-$VERSION.dmg"; echo "$OTHER_SHA  Tracker-for-GitHub-$VERSION.zip"; } > "\$dir/SHA256SUMS.txt"
    exit 0 ;;
  "auth setup-git") exit 0 ;;
esac
echo "pretend gh: unexpected call: \$*" >&2; exit 64
EOF
# Pretend git. clone builds a local "tap" from the test cask; push answers by scenario; the rest is real git.
cat > "$BIN/git" <<EOF
#!/bin/bash
who=other
[ "\${GH_TOKEN:-}" = "$TAP_TOKEN_VALUE" ] && who=tap
[ "\${GH_TOKEN:-}" = "$RELEASE_TOKEN_VALUE" ] && who=release
sub=""; skip=0
for a in "\$@"; do
  if [ \$skip = 1 ]; then skip=0; continue; fi
  case "\$a" in -C|-c) skip=1 ;; -*) ;; *) sub="\$a"; break ;; esac
done
case "\$sub" in
  clone)
    echo "git \$* | token=\$who" >> "$OUT/calls"
    dir="\${@: -1}"
    "$REAL_GIT" init -q -b main "\$dir" || exit 1
    mkdir -p "\$dir/Casks"
    cp "$ROOT/scripts/testdata/tracker-for-github.rb" "\$dir/Casks/tracker-for-github.rb"
    case "\$SCENARIO" in
      current) "$ROOT/scripts/update-cask.sh" "\$dir/Casks/tracker-for-github.rb" "$VERSION" "$SHA" > /dev/null ;;
      newer)   "$ROOT/scripts/update-cask.sh" "\$dir/Casks/tracker-for-github.rb" "9.10.0" "$OTHER_SHA" > /dev/null ;;
      wrongsha) "$ROOT/scripts/update-cask.sh" "\$dir/Casks/tracker-for-github.rb" "$VERSION" "$OTHER_SHA" > /dev/null ;;
      betacask) "$ROOT/scripts/update-cask.sh" "\$dir/Casks/tracker-for-github.rb" "$VERSION-beta.1" "$OTHER_SHA" > /dev/null ;;
      nocask)  mv "\$dir/Casks/tracker-for-github.rb" "\$dir/Casks/something-else.rb" ;;
    esac
    "$REAL_GIT" -C "\$dir" add -A && "$REAL_GIT" -C "\$dir" -c user.name=t -c user.email=t@example.invalid commit -q -m first
    cp "\$dir/Casks/"*.rb "$OUT/cask-before.rb"
    exit \$? ;;
  push)
    echo "git \$* | token=\$who" >> "$OUT/calls"
    [ "\$SCENARIO" = pushfails ] && { echo "fatal: the remote end hung up unexpectedly" >&2; exit 128; }
    exit 0 ;;
esac
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$BIN/gh" "$BIN/git"

FAILED=0; CASES=0
TAP=""; CASK=""; RC=0; RUNS=0
run() { # run <scenario> <version> <sha> [no-token]: sets RC to the exit code; output in $OUT/log
  : > "$OUT/calls"; rm -f "$OUT/cask-before.rb"
  RUNS=$((RUNS + 1))
  local n="$WORK/run-$RUNS"
  TAP="$n/tap"; CASK="$TAP/Casks/tracker-for-github.rb"
  if [ "${4:-}" = "no-token" ]; then
    (unset TAP_TOKEN; PATH="$BIN:$PATH" SCENARIO="$1" VERSION="$2" EXPECTED_SHA="$3" GH_TOKEN="$RELEASE_TOKEN_VALUE" CASK_WORK_DIR="$n" "$SCRIPT") > "$OUT/log" 2>&1
    RC=$?; return
  else
    PATH="$BIN:$PATH" SCENARIO="$1" VERSION="$2" EXPECTED_SHA="$3" GH_TOKEN="$RELEASE_TOKEN_VALUE" TAP_TOKEN="$TAP_TOKEN_VALUE" CASK_WORK_DIR="$n" "$SCRIPT" > "$OUT/log" 2>&1
  fi
  RC=$?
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
has() { grep -q -- "$1" "$2" 2>/dev/null; }
hasnt() { ! grep -q -- "$1" "$2" 2>/dev/null; }
pushes() { grep -c -E '^git .* push( |$)' "$OUT/calls" | tr -d ' '; }
commits() { "$REAL_GIT" -C "$TAP" rev-list --count HEAD 2>/dev/null || echo 0; }
only_version_and_sha_changed() {
  grep -vE '^  (version|sha256) ' "$OUT/cask-before.rb" > "$OUT/before.rest" || return 1
  grep -vE '^  (version|sha256) ' "$CASK" > "$OUT/after.rest" || return 1
  cmp -s "$OUT/before.rest" "$OUT/after.rest"
}

# Normal update: reads the published checksum with the release token, then one commit and one push with the tap token.
run normal "$VERSION" "$SHA"
check "normal: succeeds" is "$RC" 0
check "normal: read the published SHA256SUMS.txt of v$VERSION" has "^gh release download v$VERSION .*SHA256SUMS.txt.*token=release" "$OUT/calls"
check "normal: cask has the new version" has "^  version \"$VERSION\"$" "$CASK"
check "normal: cask has the new sha256" has "^  sha256 \"$SHA\"$" "$CASK"
check "normal: nothing else in the cask changed" only_version_and_sha_changed
check "normal: one new commit in the tap" is "$(commits)" 2
check "normal: commit is named for the version" is "$("$REAL_GIT" -C "$TAP" log -1 --format=%s 2>/dev/null)" "tracker-for-github $VERSION"
check "normal: commit is by the Actions bot" is "$("$REAL_GIT" -C "$TAP" log -1 --format=%an 2>/dev/null)" "github-actions[bot]"
check "normal: pushed once" is "$(pushes)" 1
check "normal: git sign-in set up with the tap token" has "^gh auth setup-git | token=tap$" "$OUT/calls"
check "normal: cloned the tap with the tap token" has "^git .*clone .*homebrew-tap.* | token=tap$" "$OUT/calls"
check "normal: pushed with the tap token" has "^git .* push | token=tap$" "$OUT/calls"
check "normal: working tree left clean" is "$("$REAL_GIT" -C "$TAP" status --porcelain 2>/dev/null)" ""
check "normal: tokens not printed" hasnt "made-up-" "$OUT/log"

# Re-run after a success: the cask already has this version and sha256, so nothing happens.
run current "$VERSION" "$SHA"
check "already current: succeeds" is "$RC" 0
check "already current: says so" has "already" "$OUT/log"
check "already current: no new commit" is "$(commits)" 1
check "already current: no push" is "$(pushes)" 0
check "already current: still checked the published checksum" has "^gh release download" "$OUT/calls"

# The build's checksum differs from the published release: refuse, touch nothing.
run mismatch "$VERSION" "$SHA"
check "checksum mismatch: fails" isnt "$RC" 0
check "checksum mismatch: says so" has "doesn't match" "$OUT/log"
check "checksum mismatch: no push" is "$(pushes)" 0

# No published release (or no SHA256SUMS.txt in it): refuse.
run norelease "$VERSION" "$SHA"
check "no release: fails" isnt "$RC" 0
check "no release: no push" is "$(pushes)" 0

# Missing tap token: a visible failure, not a silent skip.
run normal "$VERSION" "$SHA" no-token
check "missing token: fails" isnt "$RC" 0
check "missing token: names the secret" has "HOMEBREW_TAP_TOKEN" "$OUT/log"
check "missing token: no push" is "$(pushes)" 0

# The cask already has a newer version (an old release's job re-run late): never go backwards.
run newer "$VERSION" "$SHA"
check "cask already newer: fails" isnt "$RC" 0
check "cask already newer: no new commit" is "$(commits)" 1
check "cask already newer: no push" is "$(pushes)" 0

# Same version but the wrong checksum in the cask (a hand edit gone wrong): repaired like a normal update.
run wrongsha "$VERSION" "$SHA"
check "right version, wrong sha256: succeeds" is "$RC" 0
check "right version, wrong sha256: sha256 corrected" has "^  sha256 \"$SHA\"$" "$CASK"
check "right version, wrong sha256: pushed once" is "$(pushes)" 1

# The release's SHA256SUMS.txt has no line for the DMG: refuse.
run nodmgline "$VERSION" "$SHA"
check "no DMG line in SHA256SUMS.txt: fails" isnt "$RC" 0
check "no DMG line in SHA256SUMS.txt: no push" is "$(pushes)" 0

# The tap has no cask file for this app: refuse.
run nocask "$VERSION" "$SHA"
check "tap without the cask file: fails" isnt "$RC" 0
check "tap without the cask file: no push" is "$(pushes)" 0

# A beta or other pre-release never goes to Homebrew: nothing is called, and the job still passes.
run normal "$VERSION-beta.1" "$SHA"
check "pre-release: job passes" is "$RC" 0
check "pre-release: says the cask is left alone" has "pre-release" "$OUT/log"
check "pre-release: nothing called" is "$(wc -l < "$OUT/calls" | tr -d ' ')" 0

# A cask that somehow holds a pre-release of this version is replaced by the finished version.
run betacask "$VERSION" "$SHA"
check "cask holds a pre-release of this version: succeeds" is "$RC" 0
check "cask holds a pre-release of this version: now the finished version" has "^  version \"$VERSION\"$" "$CASK"
check "cask holds a pre-release of this version: pushed once" is "$(pushes)" 1

# The push itself fails: the job fails, so "Re-run failed jobs" can try again.
run pushfails "$VERSION" "$SHA"
check "push fails: fails" isnt "$RC" 0
check "push fails: a push was tried" is "$(pushes)" 1

# Bad input is refused before anything is called.
run normal '1.0"; system("x")' "$SHA"
check "malformed version: fails" isnt "$RC" 0
check "malformed version: nothing called" is "$(wc -l < "$OUT/calls" | tr -d ' ')" 0
run normal "$VERSION" "not-a-sha"
check "malformed sha256: fails" isnt "$RC" 0
check "malformed sha256: nothing called" is "$(wc -l < "$OUT/calls" | tr -d ' ')" 0

if [ "$FAILED" -ne 0 ]; then echo "publish-cask test: $FAILED of $CASES checks FAILED" >&2; exit 1; fi
echo "publish-cask.sh: $CASES checks OK"
