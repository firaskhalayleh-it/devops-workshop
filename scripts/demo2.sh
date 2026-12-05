#!/usr/bin/env bash
# Demo 2: a bad config goes out, the analysis catches it, the rollout aborts by itself.
set -euo pipefail
# shellcheck source=/dev/null
. "$(dirname "$0")/common.sh"
cd "$ROOT"
kc() { kubectl --context "$KCTX" "$@"; }
rollout() { kc -n workshop get rollout price-api -o "jsonpath=$1"; }

[ "$(rollout '{.status.phase}')" = Healthy ] || { echo "The rollout is not Healthy. Run scripts/reset.sh first." >&2; exit 1; }

say "Starting the load generator (steady traffic to the price API)"
kc -n workshop delete job loadgen --ignore-not-found >/dev/null
kc apply -f scripts/loadgen.yaml >/dev/null
say "Waiting 15 seconds so Grafana shows normal traffic first"
point "Grafana: both panels should show stable traffic and zero errors"
sleep 15

# Work in a throw-away clone, so your own repo is never changed.
CLONE="$ROOT/.workshop/demo2"
rm -rf "$CLONE"
git clone -q "$MIRROR_URL" "$CLONE"
say "Committing a bad change: FAILURE_RATE 0 -> 0.1 (10% of requests will fail)"
sed '/name: FAILURE_RATE/{n;s/value: "0"/value: "0.1"/;}' "$CLONE/deploy/deployment.yaml" > "$CLONE/deployment.tmp"
mv "$CLONE/deployment.tmp" "$CLONE/deploy/deployment.yaml"
git -C "$CLONE" diff --quiet && { echo "Nothing changed. Run scripts/reset.sh first." >&2; exit 1; }
git -C "$CLONE" diff
git -C "$CLONE" -c user.name=Presenter -c user.email=presenter@example.com -c commit.gpgsign=false \
  commit -q -am "Set FAILURE_RATE to 0.1"
git -C "$CLONE" push -q origin HEAD:main
kc -n argocd annotate application price-api argocd.argoproj.io/refresh=normal --overwrite >/dev/null
ok "Pushed. Argo CD picks it up in a few seconds"
point "Rollouts dashboard http://127.0.0.1:13100: a canary pod appears, then the analysis runs"

say "Watching the rollout (gives up after 4 minutes)"
SECONDS=0
while [ "$SECONDS" -lt 240 ]; do
  printf '   phase=%s  step=%s/3  new pods=%s  aborted=%s\n' \
    "$(rollout '{.status.phase}')" "$(rollout '{.status.currentStepIndex}')" \
    "$(rollout '{.status.updatedReplicas}')" "$(rollout '{.status.abort}')"
  [ "$(rollout '{.status.abort}')" = true ] && break
  [ "$(rollout '{.status.phase}')" = Degraded ] && break
  sleep 4
done
if [ "$(rollout '{.status.abort}')" != true ]; then
  echo "The rollout did not abort within 4 minutes. Check the Rollouts dashboard." >&2
  exit 1
fi

echo
ok "The rollout was ABORTED by the analysis. Nobody clicked anything."
kc -n workshop get pods -l app=price-api -L role
point "Grafana: the canary error rate went above the 2% limit, then the canary disappeared"
point "Rollouts dashboard: the revision is marked failed, the stable version still serves 100%"
