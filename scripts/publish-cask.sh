#!/bin/bash
# Updates this app's Homebrew cask after a release is published. Safe to run again: if the cask
# already has this version and checksum it does nothing, so a failed run is fixed with
# "Re-run failed jobs" on the cask job alone.
#
# It trusts only the published release: the DMG's checksum is read from the release's
# SHA256SUMS.txt and must equal the one the build job reported. update-cask.sh then changes only
# the version and sha256 lines. The tap token reaches git through gh's sign-in helper, so it is
# never written into an address or a settings file, and it is never printed.
#
# Reads from the environment:
#   VERSION       like 1.2.3
#   EXPECTED_SHA  the DMG's sha256 from the build job
#   GH_TOKEN      a token that can read this repository's releases
#   TAP_TOKEN     the HOMEBREW_TAP_TOKEN secret (write access to the tap)
# Meant for the release workflow. On your own computer, "gh auth setup-git" below would make gh
# the sign-in helper in your global git settings.
# Tested by scripts/test-publish-cask.sh.
set -uo pipefail
TAP_REPO="garoknows/homebrew-tap"
RELEASE_REPO="garoknows/github-tracker"
SCRIPTS="$(cd "$(dirname "$0")" && pwd)"

fail() { echo "::error::$1"; exit 1; }

VERSION="${VERSION:-}"; EXPECTED_SHA="${EXPECTED_SHA:-}"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$ ]] || fail "VERSION isn't a version like 1.2.3."
[[ "$EXPECTED_SHA" =~ ^[0-9a-f]{64}$ ]] || fail "EXPECTED_SHA isn't a sha256."
# Betas and other pre-releases (1.2.3-beta.1) never go to Homebrew: the cask is for finished versions.
case "$VERSION" in
  *-*) echo "$VERSION is a pre-release, so the Homebrew cask is left alone."; exit 0 ;;
esac
if [ -z "${TAP_TOKEN:-}" ]; then
  fail "The HOMEBREW_TAP_TOKEN secret is missing or empty, so the cask was NOT updated. Add the secret, then re-run this job."
fi
export GIT_TERMINAL_PROMPT=0   # never wait for a typed password

if [ -n "${CASK_WORK_DIR:-}" ]; then
  WORK="$CASK_WORK_DIR"; mkdir -p "$WORK" || fail "Couldn't make $WORK."
else
  WORK="$(mktemp -d "${TMPDIR:-/tmp}/publish-cask.XXXXXX")" || fail "Couldn't make a scratch folder."
  trap 'rm -rf "$WORK"' EXIT
fi

# 1. The checksum of the DMG people will actually download.
DMG="Tracker-for-GitHub-$VERSION.dmg"
gh release download "v$VERSION" --repo "$RELEASE_REPO" --pattern SHA256SUMS.txt --dir "$WORK/release" \
  || fail "Couldn't read SHA256SUMS.txt from the published release v$VERSION."
PUBLISHED_SHA="$(awk -v f="$DMG" '$2 == f { print $1 }' "$WORK/release/SHA256SUMS.txt")"
[ -n "$PUBLISHED_SHA" ] || fail "The release's SHA256SUMS.txt has no line for $DMG."
if [ "$PUBLISHED_SHA" != "$EXPECTED_SHA" ]; then
  fail "The published $DMG (sha256 $PUBLISHED_SHA) doesn't match this run's build ($EXPECTED_SHA). Cask not touched. This happens after 'Re-run all jobs', which builds a new DMG: use 'Re-run failed jobs' instead, or update the cask by hand with scripts/update-cask.sh and the published checksum."
fi

# 2. The tap, with the tap token from here on.
export GH_TOKEN="$TAP_TOKEN"
gh auth setup-git || fail "gh couldn't set itself up as git's sign-in helper."
git clone --quiet "https://github.com/$TAP_REPO.git" "$WORK/tap" || fail "Couldn't clone $TAP_REPO with HOMEBREW_TAP_TOKEN."
CASK="$WORK/tap/Casks/tracker-for-github.rb"
[ -f "$CASK" ] || fail "The tap has no Casks/tracker-for-github.rb."

CURRENT="$(sed -n -E 's/^  version "(.*)"$/\1/p' "$CASK")"
if grep -q -x "  version \"$VERSION\"" "$CASK" && grep -q -x "  sha256 \"$PUBLISHED_SHA\"" "$CASK"; then
  echo "The cask is already at $VERSION with this sha256. Nothing to do."
  exit 0
fi
# Never go backwards (an old release's job re-run after a newer release). Only finished versions
# reach this line, and a cask with a pre-release in it is treated as older than anything.
if [ "$CURRENT" != "$VERSION" ] && [ "${CURRENT#*-}" = "$CURRENT" ] && [ "$(printf '%s\n%s\n' "$CURRENT" "$VERSION" | sort -V | tail -n 1)" = "$CURRENT" ]; then
  fail "The cask is already at $CURRENT, which is newer than $VERSION. Cask not touched."
fi

# 3. Change the two lines, commit, push.
"$SCRIPTS/update-cask.sh" "$CASK" "$VERSION" "$PUBLISHED_SHA" || fail "update-cask.sh refused the update."
git -C "$WORK/tap" -c user.name="github-actions[bot]" -c user.email="41898282+github-actions[bot]@users.noreply.github.com" \
  commit --quiet -am "tracker-for-github $VERSION" || fail "Couldn't commit the cask change."
git -C "$WORK/tap" push || fail "Couldn't push to $TAP_REPO. The cask was NOT updated; re-run this job once the cause is fixed."
if grep -q -e "x-access-token" -e "$TAP_TOKEN" "$WORK/tap/.git/config"; then
  fail "The token was written into the clone's settings."
fi
echo "Cask updated to $VERSION."
