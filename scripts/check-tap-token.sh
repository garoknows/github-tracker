#!/bin/bash
# Proves the Homebrew tap token works, without changing anything: it reads the tap through
# GitHub's API, then asks git for a push that sends nothing (--dry-run), which GitHub only
# answers for a token that may write. The release workflow runs this in dry runs and in real
# releases, so a bad token is found before a release depends on it.
# The token is read from TAP_TOKEN and is never printed.
# "Changes nothing" is about the tap. Meant for the release workflow: on your own computer,
# "gh auth setup-git" below would make gh the sign-in helper in your global git settings.
# Usage: TAP_TOKEN=... scripts/check-tap-token.sh      (tested by scripts/test-check-tap-token.sh)
set -uo pipefail
TAP_REPO="garoknows/homebrew-tap"

fail() { echo "::error::$1"; exit 1; }
# Anything GitHub or git says is shown with the token blanked out, in case it is ever echoed back.
scrub() { local text="$1"; echo "${text//$TAP_TOKEN/[token hidden]}"; }

if [ -z "${TAP_TOKEN:-}" ]; then
  fail "The HOMEBREW_TAP_TOKEN secret is missing or empty, so the Homebrew cask can't be updated."
fi
export GH_TOKEN="$TAP_TOKEN"
export GIT_TERMINAL_PROMPT=0   # never wait for a typed password

# 1. Does GitHub accept the token at all?
if ! REPLY_TEXT="$(gh api "repos/$TAP_REPO" --jq .full_name 2>&1)"; then
  if echo "$REPLY_TEXT" | grep -q -E "HTTP 401|Bad credentials"; then
    fail "GitHub rejected HOMEBREW_TAP_TOKEN (401, bad credentials): it is mistyped, expired or revoked."
  fi
  scrub "$REPLY_TEXT"
  fail "HOMEBREW_TAP_TOKEN couldn't read $TAP_REPO (GitHub's answer is above)."
fi

# 2. May it push? A dry-run push of what is already there sends nothing and changes nothing.
WORK="$(mktemp -d "${TMPDIR:-/tmp}/tap-check.XXXXXX")" || fail "Couldn't make a scratch folder."
trap 'rm -rf "$WORK"' EXIT
gh auth setup-git || fail "gh couldn't set itself up as git's sign-in helper."
if ! REPLY_TEXT="$(git clone --quiet --depth 1 "https://github.com/$TAP_REPO.git" "$WORK/tap" 2>&1)"; then
  scrub "$REPLY_TEXT"
  fail "HOMEBREW_TAP_TOKEN couldn't clone $TAP_REPO (git's answer is above)."
fi
BRANCH="$(git -C "$WORK/tap" symbolic-ref --short HEAD)" || fail "Couldn't tell the tap's branch."
if ! REPLY_TEXT="$(git -C "$WORK/tap" push --dry-run origin "HEAD:refs/heads/$BRANCH" 2>&1)"; then
  scrub "$REPLY_TEXT"
  fail "HOMEBREW_TAP_TOKEN can read $TAP_REPO but can't push to it. It needs write access to that repository's contents."
fi
if grep -q -F "$TAP_TOKEN" "$WORK/tap/.git/config"; then
  fail "The token was written into the scratch clone's settings. Stopping."
fi
echo "HOMEBREW_TAP_TOKEN works: it can read and push to $TAP_REPO. Nothing was changed."
