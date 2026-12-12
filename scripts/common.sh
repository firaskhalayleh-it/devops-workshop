#!/usr/bin/env bash
# Shared by every script: the cluster name, the little printers, a tool check and the GitHub login.
# shellcheck disable=SC2034  # variables are used by the scripts that source this file

# Which laptop are we on? (WORKSHOP_OS=windows|mac|linux overrides it, for testing.)
case "${WORKSHOP_OS:-$(uname -s)}" in
  Darwin | mac) OS=mac ;;
  MINGW* | MSYS* | CYGWIN* | windows) OS=windows ;;   # Git Bash
  *) OS=linux ;;
esac

KCTX=devops-workshop                                # kubectl --context "$KCTX" ...
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
if [ "$OS" = windows ]; then
  ROOT=$(cygpath -m "$ROOT")                        # C:/Users/... is understood by Windows tools too
fi
MIRROR_URL=git://127.0.0.1:13200/workshop.git       # the in-cluster Git server, from your laptop

# Our own Helm folders, so your personal Helm setup is never touched.
export HELM_CACHE_HOME="$ROOT/.cache/helm/cache"
export HELM_CONFIG_HOME="$ROOT/.cache/helm/config"
export HELM_DATA_HOME="$ROOT/.cache/helm/data"

say()   { printf '\033[1;36m▶ %s\033[0m\n' "$*"; }    # what is happening
point() { printf '\033[1;33m👉 %s\033[0m\n' "$*"; }   # what to point at on screen
ok()    { printf '\033[1;32m✔ %s\033[0m\n' "$*"; }    # success
warn()  { printf '\033[1;31m⚠ %s\033[0m\n' "$*" >&2; } # something you should know

winget_id() {  # the Windows package for a tool
  case "$1" in
    docker) echo Docker.DockerDesktop ;;
    kind) echo Kubernetes.kind ;;
    kubectl) echo Kubernetes.kubectl ;;
    helm) echo Helm.Helm ;;
    gh) echo GitHub.cli ;;
    git) echo Git.Git ;;
  esac
}

install_hint() {  # how to install a tool on this laptop
  case "$OS:$1" in
    mac:docker) echo "brew install --cask docker-desktop" ;;
    mac:*) echo "brew install $1" ;;
    windows:*) echo "winget install --exact --id $(winget_id "$1")" ;;
    linux:docker) echo "https://docs.docker.com/engine/install" ;;
    linux:kind) echo "https://kind.sigs.k8s.io/docs/user/quick-start" ;;
    linux:kubectl) echo "https://kubernetes.io/docs/tasks/tools" ;;
    linux:helm) echo "https://helm.sh/docs/intro/install" ;;
    linux:gh) echo "https://cli.github.com" ;;
    linux:*) echo "your package manager, for example: sudo apt install $1" ;;
  esac
}

need() {  # need <tool>
  command -v "$1" >/dev/null 2>&1 || { echo "Missing tool: $1. Install it with: $(install_hint "$1")" >&2; exit 1; }
}

# The GitHub repository behind "origin", as owner/name.
github_repo() {
  git -C "$ROOT" remote get-url origin 2>/dev/null | sed -E 's#^(https://|ssh://)?(git@)?github\.com[:/]##; s#\.git$##'
}

# Demo 1 opens a pull request, so it needs a GitHub login and a repository you may push to.
# The repo owner keeps the original; everyone else gets their own fork, so pull requests land there.
ensure_github() {
  need gh
  if ! gh auth status >/dev/null 2>&1; then
    say "Logging in to GitHub: a browser opens, paste the code shown here"
    gh auth login --hostname github.com --git-protocol https --web || return 1
    gh auth setup-git >/dev/null 2>&1 || true        # git push uses the same login
  fi

  local repo
  repo=$(github_repo)
  [ -n "$repo" ] || { echo "This folder has no GitHub 'origin' remote. Clone the repo with git clone." >&2; return 1; }
  if [ "$(gh api "repos/$repo" --jq .permissions.push 2>/dev/null)" != true ]; then
    say "Making your own copy (fork) of $repo on GitHub"
    # The fork becomes "origin"; the original becomes "upstream", so "git pull" still gets the presenter's updates.
    # Done by hand, not with "gh repo fork --remote": that refuses with "a git remote named
    # 'origin' already exists" when the remote name is given, and fails if "upstream" exists.
    gh repo fork "$repo" --remote=false >/dev/null 2>&1 || true   # also fine if the fork exists
    local me fork
    me=$(gh api user --jq .login) || return 1
    fork=$(gh api "repos/$me/${repo#*/}" --jq .full_name 2>/dev/null) ||
      { echo "Could not find your fork of $repo on GitHub. Fork it on github.com and run this again." >&2; return 1; }
    if git -C "$ROOT" remote get-url upstream >/dev/null 2>&1; then
      git -C "$ROOT" remote set-url upstream "https://github.com/$repo.git"
      git -C "$ROOT" remote set-url origin "https://github.com/$fork.git"
    else
      git -C "$ROOT" remote rename origin upstream               # your branches now follow upstream
      git -C "$ROOT" remote add origin "https://github.com/$fork.git"
    fi
    git -C "$ROOT" fetch -q origin || return 1
    gh auth setup-git >/dev/null 2>&1 || true        # pushing to the fork uses the same login
    repo=$(github_repo)
    gh repo set-default "$repo" >/dev/null 2>&1 || true
    gh api -X PUT "repos/$repo/actions/permissions" -F enabled=true >/dev/null 2>&1 || true
    ok "Your fork: https://github.com/$repo"
    point "Open https://github.com/$repo/actions once. If GitHub asks to enable workflows, click the green button."
  fi
  ok "GitHub is ready for demo 1 (repository: $repo)"
}
