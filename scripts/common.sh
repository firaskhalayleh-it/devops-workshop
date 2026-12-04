#!/usr/bin/env bash
# Shared by every script: the cluster name, the little printers and a tool check.
# shellcheck disable=SC2034  # variables are used by the scripts that source this file

KCTX=devops-workshop                                # kubectl --context "$KCTX" ...
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
MIRROR_URL=git://127.0.0.1:13200/workshop.git       # the in-cluster Git server, from your laptop

# Our own Helm folders, so your personal Helm setup is never touched.
export HELM_CACHE_HOME="$ROOT/.cache/helm/cache"
export HELM_CONFIG_HOME="$ROOT/.cache/helm/config"
export HELM_DATA_HOME="$ROOT/.cache/helm/data"

say()   { printf '\033[1;36m▶ %s\033[0m\n' "$*"; }    # what is happening
point() { printf '\033[1;33m👉 %s\033[0m\n' "$*"; }   # what to point at on screen
ok()    { printf '\033[1;32m✔ %s\033[0m\n' "$*"; }    # success

need() {  # need <tool> <install hint>
  command -v "$1" >/dev/null 2>&1 || { echo "Missing tool: $1. Install it with: $2" >&2; exit 1; }
}
