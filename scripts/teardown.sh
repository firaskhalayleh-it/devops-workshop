#!/usr/bin/env bash
# Deletes the demo cluster and ONLY its entries in ~/.kube/config. Nothing else.
set -euo pipefail
# shellcheck source=/dev/null
. "$(dirname "$0")/common.sh"
need kind "brew install kind"
need kubectl "brew install kubectl"

say "Deleting the kind cluster devops-workshop"
kind delete cluster --name devops-workshop

say "Removing its kubeconfig entries"
kubectl config delete-context "$KCTX" 2>/dev/null || true
kubectl config delete-context kind-devops-workshop 2>/dev/null || true
kubectl config delete-cluster kind-devops-workshop 2>/dev/null || true
kubectl config delete-user kind-devops-workshop 2>/dev/null || true
ok "Gone. Your other kubectl contexts were not touched."
