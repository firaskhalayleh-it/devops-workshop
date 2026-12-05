#!/usr/bin/env bash
# One-time setup (safe to run again): kind cluster + Argo Rollouts + Prometheus/Grafana + Argo CD + the app.
# Needs internet. Afterwards the demos 2 and 3 work with Wi-Fi off.
set -euo pipefail
# shellcheck source=/dev/null
. "$(dirname "$0")/common.sh"
cd "$ROOT"

# Read the first "image:" value of a manifest.
image_of() { sed -n 's/^ *image: *//p' "$1" | head -n 1; }
kc() { kubectl --context "$KCTX" "$@"; }
helm_install() {  # helm_install <release> <chart> <version> <namespace> <values file>
  helm --kube-context "$KCTX" upgrade --install "$1" "$2" --version "$3" \
    --namespace "$4" --create-namespace -f "$5" --wait --timeout 5m >/dev/null
}

say "Checking tools"
need docker "brew install --cask docker   (Linux: https://docs.docker.com/engine/install)"
need kind "brew install kind   (Linux: https://kind.sigs.k8s.io/docs/user/quick-start)"
need kubectl "brew install kubectl   (Linux: https://kubernetes.io/docs/tasks/tools)"
need helm "brew install helm   (Linux: https://helm.sh/docs/intro/install)"
need gh "brew install gh   (Linux: https://cli.github.com)"
need git "brew install git   (Linux: apt install git)"
docker info >/dev/null 2>&1 || { echo "Docker is not running. Start Docker Desktop and try again." >&2; exit 1; }

# ---- 1. The cluster, without disturbing your other kubectl contexts ----
mkdir -p "$HOME/.kube"
# Backups live OUTSIDE ~/.kube: Lens imports every file in that folder as more clusters.
if [ -f "$HOME/.kube/config" ]; then
  mkdir -p "$HOME/.kube-backups/devops-workshop"
  BACKUP="$HOME/.kube-backups/devops-workshop/config-$(date +%Y%m%d-%H%M%S)"
  cp "$HOME/.kube/config" "$BACKUP"
  ok "Backed up your kubeconfig to $BACKUP"
fi
PREVIOUS=$(kubectl config current-context 2>/dev/null || true)

if kind get clusters 2>/dev/null | grep -qx devops-workshop; then
  ok "Cluster devops-workshop already exists"
else
  say "Creating the kind cluster (one node)"
  kind create cluster --config scripts/kind-config.yaml
fi

# kind names the context "kind-devops-workshop"; we use the shorter "devops-workshop".
if kubectl config get-contexts -o name | grep -qx kind-devops-workshop; then
  kubectl config delete-context "$KCTX" >/dev/null 2>&1 || true
  kubectl config rename-context kind-devops-workshop "$KCTX"
fi
# kind switched your active context to the new cluster. Switch back to what you had.
if [ -n "$PREVIOUS" ] && [ "$PREVIOUS" != kind-devops-workshop ]; then
  kubectl config use-context "$PREVIOUS" >/dev/null
  ok "Your active kubectl context is still: $PREVIOUS"
fi

# ---- 2. Images go into the cluster node, so nothing is pulled later ----
APP_IMAGE=$(image_of deploy/rollout.yaml)
LOADGEN_IMAGE=$(image_of scripts/loadgen.yaml)
say "Building the app image $APP_IMAGE"
docker build -q -t "$APP_IMAGE" app/ >/dev/null
say "Building the Git server image"
docker build -q -t workshop/git-mirror:2.52.1 scripts/git-mirror >/dev/null
for img in "$APP_IMAGE" workshop/git-mirror:2.52.1; do
  say "Loading $img into the cluster"
  kind load docker-image "$img" --name devops-workshop
done
# Ready-made images are pulled by the cluster node itself ("kind load" trips over multi-arch images).
say "Pre-pulling the load generator image $LOADGEN_IMAGE into the cluster"
docker exec devops-workshop-control-plane crictl pull "$LOADGEN_IMAGE" >/dev/null

# ---- 3. Controllers first, so their CRDs exist before we use them ----
say "Installing Argo Rollouts"
helm_install argo-rollouts oci://ghcr.io/argoproj/argo-helm/argo-rollouts 2.43.12 argo-rollouts scripts/values/argo-rollouts.yaml

say "Creating the Grafana admin login (random, stored only in the cluster)"
kc create namespace monitoring --dry-run=client -o yaml | kc apply -f - >/dev/null
if ! kc -n monitoring get secret grafana-admin >/dev/null 2>&1; then
  kc -n monitoring create secret generic grafana-admin \
    --from-literal=admin-user=admin --from-literal=admin-password="$(openssl rand -hex 16)" >/dev/null
fi

say "Installing Prometheus and Grafana (takes a few minutes)"
helm_install kps oci://ghcr.io/prometheus-community/charts/kube-prometheus-stack 94.5.0 monitoring scripts/values/kube-prometheus-stack.yaml
say "Waiting for Prometheus"
until kc -n monitoring get pod prometheus-kps-prometheus-0 >/dev/null 2>&1; do sleep 3; done
kc -n monitoring wait --for=condition=Ready pod/prometheus-kps-prometheus-0 --timeout=300s >/dev/null

say "Installing Argo CD"
helm_install argocd oci://ghcr.io/argoproj/argo-helm/argo-cd 10.20.4 argocd scripts/values/argocd.yaml

# ---- 4. The in-cluster Git server, filled with your committed code ----
say "Starting the in-cluster Git server"
kc apply -f scripts/git-mirror/git-mirror.yaml >/dev/null
kc -n git rollout status deploy/git-mirror --timeout=120s >/dev/null
until git ls-remote "$MIRROR_URL" >/dev/null 2>&1; do sleep 2; done

if ! git diff --quiet HEAD -- deploy argocd 2>/dev/null; then
  echo "⚠ deploy/ or argocd/ has uncommitted changes. The cluster gets the COMMITTED version only."
fi
say "Pushing your committed code to the Git server as 'main' and 'baseline'"
git push -q --force "$MIRROR_URL" HEAD:refs/heads/main HEAD:refs/heads/baseline

# ---- 5. Hand the app to Argo CD ----
say "Creating the Argo CD application"
kc apply -f argocd/application.yaml >/dev/null
kc -n argocd annotate application price-api argocd.argoproj.io/refresh=normal --overwrite >/dev/null

# If the app already runs and the image changed (e.g. after a CI build), Argo Rollouts starts a canary.
# The analysis needs real traffic, so the load generator runs while we wait.
if kc -n workshop get rollout price-api >/dev/null 2>&1; then
  say "Sending test traffic while the new version is checked"
  kc -n workshop delete job loadgen --ignore-not-found >/dev/null
  kc apply -f scripts/loadgen.yaml >/dev/null
  # A canary aborted by an earlier run without traffic: let it try again.
  if [ "$(kc -n workshop get rollout price-api -o jsonpath='{.status.abort}')" = true ]; then
    kc -n workshop patch rollout price-api --subresource=status --type merge -p '{"status":{"abort":false}}' >/dev/null
  fi
fi

say "Waiting until Argo CD runs this exact commit and the app is Healthy (up to 5 minutes)"
WANTED=$(git rev-parse HEAD)
app() { kc -n argocd get application price-api -o "jsonpath=$1" 2>/dev/null; }
rollout() { kc -n workshop get rollout price-api -o "jsonpath=$1" 2>/dev/null; }
ready() {
  [ "$(app '{.status.sync.revision}')" = "$WANTED" ] && [ "$(app '{.status.sync.status}')" = Synced ] &&
    [ "$(rollout '{.status.phase}')" = Healthy ] && [ "$(rollout '{.status.abort}')" != true ]
}
for _ in $(seq 1 60); do ready && break; sleep 5; done
kc -n workshop delete job loadgen --ignore-not-found >/dev/null
ready || { echo "The app is not Healthy. Look at: kubectl --context $KCTX -n workshop get rollout price-api" >&2; exit 1; }
ok "Everything is up"

# ---- 6. What to open ----
ARGO_PASSWORD=$(kc -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d)
GRAFANA_PASSWORD=$(kc -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d)
echo
point "Argo CD         http://127.0.0.1:18080   login: admin / $ARGO_PASSWORD"
point "Grafana         http://127.0.0.1:13000   login: admin / $GRAFANA_PASSWORD"
point "Rollouts        http://127.0.0.1:13100   (no login)"
point "Prometheus      http://127.0.0.1:19090   (no login)"
point "Lens            the cluster shows up as '$KCTX' (it reads ~/.kube/config)"
