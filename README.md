# devops-workshop

A small price API, shipped the safe way. Three live demos show what a modern pipeline gives you:
tests that block bad code, a release that rolls itself back, and a cluster that always matches Git.

## Tech stack

| Part | What | Version |
|---|---|---|
| App | Python 3.12, Django, gunicorn, prometheus_client | see `app/requirements.txt` |
| CI | GitHub Actions: ruff, tests, build, Trivy scan, cosign signature | `.github/workflows/ci.yml` |
| Cluster | kind (one node, Kubernetes v1.37.0) | `scripts/kind-config.yaml` |
| GitOps | Argo CD (Helm chart 10.20.4) | `argocd/application.yaml` |
| Releases | Argo Rollouts (Helm chart 2.43.12), canary + automatic analysis | `deploy/rollout.yaml` |
| Monitoring | Prometheus + Grafana (kube-prometheus-stack 94.5.0) | `scripts/values/` |
| Git server | `git daemon` inside the cluster, so demos 2 and 3 work offline | `scripts/git-mirror/` |

## Repo layout

```
app/        the Django price API and its Dockerfile
deploy/     the Kubernetes manifests (Argo CD watches this folder)
argocd/     the Argo CD Application
scripts/    setup, demos, reset, teardown, load generator, Helm values
.github/    CI pipeline
```

## Prerequisites

`docker` (running), `kind`, `kubectl`, `helm`, `gh` (logged in: `gh auth login`), `git`.
macOS: `brew install kind kubectl helm gh`, plus Docker Desktop. Linux: see the links printed by `scripts/setup.sh`.

## One-time setup (needs internet, about 10 minutes)

```
scripts/setup.sh
```

It creates the cluster, installs everything, builds the app image, loads every image into the cluster
(so Wi-Fi can be off later), and prints the URLs and logins. It is safe to run again.
Do not delete the cluster before the talk: the images live inside it.
After a change lands on `main` (CI then commits a new image tag), run `git pull && scripts/setup.sh` once while online,
so the new image is built into the cluster too.

| What | URL (your laptop only, 127.0.0.1) |
|---|---|
| Argo CD | http://127.0.0.1:18080 (user `admin`, password printed by setup) |
| Grafana | http://127.0.0.1:13000 (user `admin`, password printed by setup) |
| Rollouts dashboard | http://127.0.0.1:13100 |
| Prometheus | http://127.0.0.1:19090 |
| Git server (push) | git://127.0.0.1:13200/workshop.git |

**Lens:** the cluster appears automatically as `devops-workshop`, because Lens reads `~/.kube/config`.
Its API address is fixed at `https://127.0.0.1:16443`, so Lens keeps working after `teardown.sh` + `setup.sh`.
setup.sh backs up your kubeconfig to `~/.kube-backups/devops-workshop/` (not inside `~/.kube`, which Lens would import).
Your active kubectl context is never changed; every script uses `--context devops-workshop`.

Open these tabs before you start: Argo CD, Grafana (dashboard "price-api: stable vs canary"), Rollouts dashboard.

## The three demos

The full step-by-step script (what the terminal prints, what to show, what to say, fallbacks):
[docs/presenter-guide.md](docs/presenter-guide.md).

Run each one from the repo root. Run `scripts/reset.sh` between demos.

### Demo 1: CI blocks a broken change (needs internet)

```
scripts/demo1.sh
```

- **Say:** "I change one test so it can never pass, and open a pull request."
- **Point at:** the GitHub Actions page printed at the end. The `test` job turns red. Nothing is built, nothing is deployed.
- **Message:** the pipeline catches the bug before anyone reviews the code. Build, scan, sign and deploy only run
  on `main` and only after `test` passes, so a broken change can never reach the cluster.

### Demo 2: a bad release stops itself (works offline)

```
scripts/demo2.sh
```

- **Say:** "A config change makes 10% of requests fail. Watch what the cluster does without me."
- **Point at:** Grafana first (normal traffic), then the Rollouts dashboard: a canary pod appears, an analysis runs,
  the canary fails, the rollout is aborted. In Grafana the canary error rate crosses the 2% line.
- **Message:** Prometheus measured the new version on real traffic and the rollout rolled back by itself. Git still holds the bad commit, which is realistic; `reset.sh` fixes that.

### Demo 3: Git is the source of truth (works offline)

```
scripts/demo3.sh
```

- **Step A, say:** "I change `replicas` from 3 to 5 in Git." **Point at:** Argo CD going OutOfSync, then Synced, and 2 new pods.
- **Step B, press Enter, say:** "Now someone changes the cluster by hand." The script runs `kubectl scale` to 1 replica.
  **Point at:** Argo CD undoing it and putting it back to 5 (self-heal).
- **Message:** nobody can drift the cluster away from Git for long.

## Reset

```
scripts/reset.sh
```

Takes under 2 minutes. It puts the Git server back to the `baseline` commit, stops the load generator, makes the Rollout
Healthy again, and (if online) closes the demo 1 pull requests and deletes their branches.
To remove everything: `scripts/teardown.sh` (deletes the cluster and only its kubeconfig entries).

## Good to know: what "5%" means here

The canary step says `setWeight: 5`. There is no traffic router, so Argo Rollouts can only split by whole pods.
With 3 replicas, 5% rounds up to **1 canary pod** running next to the 3 stable pods, so it receives
about a quarter of the requests (measured in rehearsal: ~20%). In a real cluster you would add a router (ingress or service mesh) for exact percentages.

## Security notes

- **No secrets in Git.** The Grafana password is random, created by `setup.sh`, and lives only in the cluster. The Argo CD password is generated by Argo CD itself.
- **CI is least-privilege.** Workflow permissions start at none; each job asks only for what it needs. Actions are pinned to full commit SHAs. No `pull_request_target`, no self-hosted runners, no cluster credentials in CI.
- **Supply chain.** Images are scanned with Trivy (CRITICAL fails the build) and signed with cosign (keyless, by digest).
- **Containers.** Non-root user (10001), read-only root filesystem, all Linux capabilities dropped, no privilege escalation, default seccomp, no service account token. The `workshop` namespace enforces the `restricted` Pod Security level.
- **Network exposure.** Every published port is bound to 127.0.0.1 only, never to your network. The in-cluster Git server accepts pushes only through that local port.
- **Your other clusters are safe.** `setup.sh` backs up `~/.kube/config`, restores your active context, and every command names the `devops-workshop` context. Helm uses its own folder (`.cache/helm`), not your personal setup.
- **GitHub repository settings.** Secret scanning with push protection, Dependabot alerts and security updates,
  private vulnerability reporting. Actions: only GitHub-owned and an explicit allowlist (docker, trivy, cosign),
  full-SHA pinning required, default token read-only, workflows from outside contributors need approval.
  `main` cannot be force-pushed or deleted. Commits use a GitHub no-reply email, not a personal address.
- **CI never touches your laptop.** It runs only on GitHub-hosted runners and never gets cluster credentials; the cluster
  pulls changes from Git (GitOps), nothing pushes into it.
- **Demo shortcuts, not for production:** Argo CD runs plain HTTP, and the Git server has no login (it is reachable only on your laptop and inside the cluster).

## If it fails on stage

**Before the talk:** record each demo once (macOS: Cmd+Shift+5; Linux: OBS or the GNOME screen recorder).
Save the files in one known folder, for example `~/Movies/workshop-recordings/demo1.mov`, `demo2.mov`, `demo3.mov`.
Keep that folder open in Finder, so switching to a recording takes one double-click.

**Quick recovery:**

| Problem | Do this |
|---|---|
| A demo got stuck or was interrupted | `scripts/reset.sh`, then run the demo again |
| Reset does not help, or something looks broken | `scripts/setup.sh` (safe to re-run, fixes most things) |
| Everything is broken and you have time | `scripts/teardown.sh`, then `scripts/setup.sh` (needs internet) |
| No time at all | Play the recording and keep talking |
