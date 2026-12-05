#!/usr/bin/env bash
# Demo 1: a pull request with a failing test. CI runs on GitHub and blocks the change. Needs internet.
set -euo pipefail
# shellcheck source=/dev/null
. "$(dirname "$0")/common.sh"
cd "$ROOT"
ensure_github || exit 1
REPO=$(github_repo)   # your fork, or the original if it is yours

TEST_FILE=app/priceapi/tests.py
BRANCH="demo/broken-test-$(date +%Y%m%d-%H%M%S)"
ORIGINAL=$(git rev-parse --abbrev-ref HEAD)

if ! git diff --quiet HEAD; then
  echo "You have uncommitted changes. Commit or stash them first." >&2
  exit 1
fi
# Whatever happens, put you back on your own branch.
trap 'git checkout -q "$ORIGINAL"' EXIT

say "Creating branch $BRANCH from main"
git fetch -q origin main
git checkout -q -b "$BRANCH" origin/main

say "Breaking the test on purpose: a price must be -1 (never true)"
sed '/\["price"\] > 0/s/> 0/== -1/' "$TEST_FILE" > "$TEST_FILE.tmp"
mv "$TEST_FILE.tmp" "$TEST_FILE"
git diff --quiet && { echo "Could not find the price assertion in $TEST_FILE." >&2; exit 1; }
git diff
git -c commit.gpgsign=false commit -q -am "Demo: break the price test on purpose"

say "Pushing the branch and opening a pull request"
git push -q -u origin "$BRANCH"
gh pr create --repo "$REPO" --base main --head "$BRANCH" \
  --title "Demo: broken test" --body "Opened by the demo. CI should fail on this pull request."

ok "Pull request opened"
point "GitHub Actions: https://github.com/$REPO/actions   (the test job turns red, nothing is built)"
