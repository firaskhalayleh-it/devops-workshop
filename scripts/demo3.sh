#!/usr/bin/env bash
# Demo 3: Git is the source of truth. Change Git and the cluster follows; change the cluster and Argo CD undoes it.
# Usage: demo3.sh [--yes]     (--yes skips the pause between step A and step B)
set -euo pipefail
# shellcheck source=/dev/null
. "$(dirname "$0")/common.sh"
cd "$ROOT"
kc() { kubectl --context "$KCTX" "$@"; }
rollout() { kc -n workshop get rollout price-api -o "jsonpath=$1"; }
counts() { echo "wanted=$(rollout '{.spec.replicas}') ready=$(rollout '{.status.readyReplicas}')"; }

# Print the pod counts every time they change, until we reach 5/5 (or give up).
watch_until_five() {
  local last="" now=""
  while [ "$SECONDS" -lt "$1" ]; do
    now=$(counts)
    [ "$now" = "$last" ] || echo "   $now"
    last=$now
    [ "$now" = "wanted=5 ready=5" ] && return 0
    sleep 1
  done
  echo "Gave up waiting for 5 pods." >&2
  return 1
}

say "Step A: change the replica count in Git (3 -> 5)"
CLONE="$ROOT/.workshop/demo3"
rm -rf "$CLONE"
git clone -q "$MIRROR_URL" "$CLONE"
sed 's/^  replicas: 3$/  replicas: 5/' "$CLONE/deploy/rollout.yaml" > "$CLONE/rollout.tmp"
mv "$CLONE/rollout.tmp" "$CLONE/deploy/rollout.yaml"
git -C "$CLONE" diff --quiet && { echo "Nothing changed. Run scripts/reset.sh first." >&2; exit 1; }
git -C "$CLONE" diff
git -C "$CLONE" -c user.name=Presenter -c user.email=presenter@example.com -c commit.gpgsign=false \
  commit -q -am "Scale price-api to 5 replicas"
git -C "$CLONE" push -q origin HEAD:main
kc -n argocd annotate application price-api argocd.argoproj.io/refresh=normal --overwrite >/dev/null
point "Argo CD http://127.0.0.1:18080: the app turns OutOfSync, then Synced, and 2 new pods appear"
SECONDS=0
watch_until_five 120
ok "Step A done: Git said 5, the cluster now has 5"

if [ "${1:-}" != "--yes" ]; then
  echo
  read -r -p "Press Enter for step B (a manual change behind Git's back) " _
fi

say "Step B: scale the rollout to 1 by hand with kubectl"
point "Argo CD: watch the app turn OutOfSync, then fix itself"
kc -n workshop scale rollout price-api --replicas=1
SECONDS=0
watch_until_five 120
ok "Step B done: Argo CD undid the manual change and put it back to 5"
