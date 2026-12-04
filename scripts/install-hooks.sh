#!/bin/sh
# Turns on this repository's hooks for this clone (they live in scripts/hooks): the gitleaks
# pre-commit scan, and pre-push, which runs a check of your own if you set one (see CONTRIBUTING.md).
git -C "$(dirname "$0")/.." config core.hooksPath scripts/hooks
echo "Pre-commit secret scan enabled (gitleaks protect --staged)."
