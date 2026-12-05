# devops-workshop

A small price API, shipped the safe way. Three live demos show what a modern pipeline gives you:
tests that block bad code, a release that rolls itself back, and a cluster that always matches Git.

## Start here (about 15 minutes, needs internet)

**Windows:** open PowerShell once and install Git:

```
winget install --id Git.Git -e
```

Then open **Git Bash** (Start menu) and run the three lines below.

**macOS and Linux:** open Terminal and run:

```
git clone https://github.com/firaskhalayleh-it/devops-workshop.git
cd devops-workshop
scripts/setup.sh
```

`setup.sh` does the rest, and it is safe to run again:

1. It installs the missing tools (Docker Desktop, kind, kubectl, helm, gh). It asks first, then uses winget on Windows or Homebrew on macOS. On Linux it prints the install links.
2. It starts Docker Desktop.
3. It logs you in to GitHub and makes your own copy (fork) of this repo, for demo 1.
4. It builds the local cluster with everything inside and prints the links and passwords below.

Steps 1 to 3 may ask you something. After that it runs by itself.

| Open | Link (only on your laptop) |
|---|---|
| Argo CD | http://127.0.0.1:18080 (user `admin`, password printed by setup) |
| Grafana | http://127.0.0.1:13000 (user `admin`, password printed by setup), dashboard "price-api: stable vs canary" |
| Rollouts dashboard | http://127.0.0.1:13100 |
| Prometheus | http://127.0.0.1:19090 |

**Lens** shows the cluster as `devops-workshop`. Your other kubectl contexts are never changed, and setup backs up
`~/.kube/config` to `~/.kube-backups/devops-workshop/` first.

## The three demos

Run each from the repo folder, and run `scripts/reset.sh` between demos.

| Demo | Run | What happens |
|---|---|---|
| 1. CI blocks a broken change (needs internet) | `scripts/demo1.sh` | A test is broken on purpose and a pull request is opened on your repo. On the GitHub Actions page the `test` job turns red; nothing is built or deployed. |
| 2. A bad release stops itself (works offline) | `scripts/demo2.sh` | A config change makes 10% of requests fail. A canary pod starts, Prometheus measures it, the analysis fails and the rollout aborts by itself. Watch Grafana and the Rollouts dashboard. |
| 3. Git is the source of truth (works offline) | `scripts/demo3.sh` | Step A: replicas 3 → 5 in Git, and Argo CD adds 2 pods. Press Enter. Step B: someone scales to 1 by hand, and Argo CD puts it back to 5. |

**Presenter notes**
- Demo 1: build, scan, sign and deploy only run on `main` after `test` passes, so a broken change never reaches the cluster.
- Demo 2: Git still holds the bad commit, which is realistic; `reset.sh` puts it back.
- Demo 2 percentages: the canary step says 5%, but without a traffic router the split is by whole pods, so 1 canary pod next to 3 stable pods gets about a quarter of the traffic.

## Reset and clean up

| Command | What it does |
|---|---|
| `scripts/reset.sh` | Back to the start in under 2 minutes. If online, it also closes the demo 1 pull requests. |
| `git pull && scripts/setup.sh` | Gets the latest version (run it once while online after changes land on `main`). |
| `scripts/teardown.sh` | Deletes the cluster and only its kubeconfig entries. |

## If something fails

| Problem | Do this |
|---|---|
| A demo got stuck or was interrupted | `scripts/reset.sh`, then run the demo again |
| Something still looks broken | `scripts/setup.sh` again (it fixes most things) |
| Everything is broken and you have time | `scripts/teardown.sh`, then `scripts/setup.sh` (needs internet) |
| "Still not found" after the tools were installed | Close the terminal, open a new one (Windows: Git Bash), run `scripts/setup.sh` again |
| "Docker did not start" | Open Docker Desktop, accept its terms (no sign-in needed). Windows: allow the WSL install and restart if asked. Then run setup again |
| `$'\r': command not found` (Windows) | The repo was cloned with Windows line endings. Delete the folder and clone again with the commands above |
| "port is already allocated" or "access permissions" on a port (Windows) | Windows reserves some ports. Restart the computer and run setup again; see `netsh interface ipv4 show excludedportrange protocol=tcp` |
| Demo 1: the Actions page says workflows are disabled | Click the green "enable" button once on your fork's Actions page |
| On stage, no time | Play your recording of the demo and keep talking |

Before the talk, record each demo once (macOS: Cmd+Shift+5; Windows: Win+Alt+R; Linux: OBS) and keep the files in one folder.

## What is inside

| Part | What |
|---|---|
| `app/` | Python 3.12, Django, gunicorn, prometheus_client; a multi-stage, non-root Dockerfile |
| `.github/` | GitHub Actions: ruff, tests, build, Trivy scan, cosign signature, then a commit with the new image tag |
| `deploy/` | The Kubernetes manifests that Argo CD watches: Rollout (canary), analysis, Service, monitoring |
| `argocd/` | The Argo CD Application |
| `scripts/` | setup, demos, reset, teardown, the tool installer, the kind config, Helm values and the in-cluster Git server |

Versions: kind with Kubernetes v1.37.0, Argo CD chart 10.20.4, Argo Rollouts chart 2.43.12, kube-prometheus-stack 94.5.0.
A small `git daemon` runs inside the cluster, so demos 2 and 3 work with Wi-Fi off.

## Security notes

- **No secrets in Git.** The Grafana password is random and lives only in the cluster; Argo CD makes its own.
- **Least-privilege CI.** Workflow permissions start at none, actions are pinned to full commit SHAs, there is no `pull_request_target`, and CI never gets cluster credentials: the cluster pulls from Git (GitOps).
- **Supply chain.** Images are scanned with Trivy (CRITICAL fails the build) and signed with cosign (keyless, by digest).
- **Containers.** Non-root, read-only root filesystem, all capabilities dropped, no privilege escalation, default seccomp; the `workshop` namespace enforces the `restricted` Pod Security level.
- **Only your laptop.** Every port is bound to 127.0.0.1. Your other clusters are safe: every command names the `devops-workshop` context, and Helm uses its own folder (`.cache/helm`).
- **Tool installs** come only from winget or Homebrew, and only after you answer yes.
- **GitHub settings.** Secret scanning with push protection, Dependabot, private vulnerability reporting, an allowlist of actions, and `main` cannot be force-pushed or deleted.
- **Demo shortcuts, not for production:** Argo CD runs plain HTTP, and the in-cluster Git server has no login (it is reachable only from your laptop).
