#!/usr/bin/env bash
# Puts everything back to the starting point. Takes well under 2 minutes.
set -euo pipefail
# shellcheck source=/dev/null
. "$(dirname "$0")/common.sh"
cd "$ROOT"
START=$SECONDS
kc() { kubectl --context "$KCTX" "$@"; }
rollout() { kc -n workshop get rollout price-api -o "jsonpath=$1"; }
app() { kc -n argocd get application price-api -o "jsonpath=$1"; }
BASELINE=$(git ls-remote "$MIRROR_URL" refs/heads/baseline | cut -f1)
# Done when Argo CD has synced the baseline commit and the rollout is Healthy and not aborted.
is_healthy() {
  [ "$(app '{.status.sync.revision}')" = "$BASELINE" ] && [ "$(app '{.status.sync.status}')" = Synced ] &&
    [ "$(rollout '{.status.phase}')" = Healthy ] && [ "$(rollout '{.status.abort}')" != true ]
}

say "Putting Git back to the 'baseline' commit"
CLONE="$ROOT/.workshop/reset"
rm -rf "$CLONE"
git clone -q --branch baseline "$MIRROR_URL" "$CLONE"
git -C "$CLONE" push -q --force origin baseline:main

say "Stopping the load generator"
kc -n workshop delete job loadgen --ignore-not-found >/dev/null

say "Telling Argo CD to look at Git now"
kc -n argocd annotate application price-api argocd.argoproj.io/refresh=hard --overwrite >/dev/null

say "Waiting for the rollout to be Healthy again"
for _ in $(seq 1 12); do is_healthy && break; sleep 5; done
if ! is_healthy; then
  # Git is back to the stable version but the old "aborted" flag is still set. Clear it by hand.
  say "Clearing the abort flag"
  kc -n workshop patch rollout price-api --subresource=status --type merge -p '{"status":{"abort":false}}' >/dev/null
  for _ in $(seq 1 12); do is_healthy && break; sleep 5; done
fi
is_healthy || { echo "Rollout is still not Healthy. Check: kubectl --context $KCTX -n workshop get rollout price-api" >&2; exit 1; }
rm -rf "$CLONE"

# Close demo 1 pull requests, only when GitHub is reachable. Best effort: a failure here is not fatal.
if git remote get-url origin >/dev/null 2>&1 && curl -fsS -m 3 -o /dev/null https://api.github.com \
   && gh auth status >/dev/null 2>&1; then
  say "Closing demo 1 pull requests and deleting their branches"
  REPO=$(github_repo)
  gh pr list --repo "$REPO" --state open --json number,headRefName \
    --jq '.[] | select(.headRefName | startswith("demo/broken-test-")) | .number' |
    while read -r number; do gh pr close --repo "$REPO" "$number" --delete-branch >/dev/null; done || true
  git ls-remote --heads origin 'demo/broken-test-*' | sed 's|.*refs/heads/||' |
    while read -r branch; do git push -q origin --delete "$branch"; done || true
else
  say "No GitHub remote or no internet, skipping the pull request cleanup"
fi

ok "Reset done in $((SECONDS - START)) seconds"
