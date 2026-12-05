# devops-workshop

A small price app, and three short demos about DevOps:

1. A test fails, so the bad code is stopped.
2. A bad update goes out, and it is undone by itself.
3. The cluster always follows what is in Git.

**Learn with pictures:** https://firaskhalayleh-it.github.io/devops-workshop/ (English and Arabic)

## Start here

You need internet for this part. It takes about 15 minutes.

**On Windows:** first open PowerShell and install Git:

```
winget install --id Git.Git -e
```

Then open **Git Bash** from the Start menu, and type the 3 lines below.

**On Mac or Linux:** open Terminal and type:

```
git clone https://github.com/firaskhalayleh-it/devops-workshop.git
cd devops-workshop
scripts/setup.sh
```

`setup.sh` does everything for you:

1. It installs the tools you are missing: Docker Desktop, kind, kubectl, helm and gh. It asks you first.
2. It starts Docker Desktop.
3. It logs you in to GitHub and makes your own copy (a fork) of this project. Demo 1 needs it.
4. It builds a small cluster on your laptop, and shows you the links and passwords.

It may ask you questions in steps 1 to 3. After that, you can wait.
If something goes wrong, just run `scripts/setup.sh` again.

When it is done, open these pages:

| Page | Link |
|---|---|
| Argo CD | http://127.0.0.1:18080 (user `admin`, the password is shown by setup) |
| Grafana | http://127.0.0.1:13000 (user `admin`, the password is shown by setup) |
| Rollouts | http://127.0.0.1:13100 |
| Prometheus | http://127.0.0.1:19090 |

The links work only on your laptop.
In Lens, the cluster is called `devops-workshop`. Your other clusters are not changed.

## The demos

Run `scripts/reset.sh` before each demo.

| Demo | Type | What you see |
|---|---|---|
| 1. A failing test stops bad code (needs internet) | `scripts/demo1.sh` | A test is broken on purpose. A pull request opens on GitHub. The `test` check turns red, and nothing is deployed. |
| 2. A bad update stops itself (no internet needed) | `scripts/demo2.sh` | The new version fails 10% of requests. One new pod starts, Prometheus sees the errors, and the update is cancelled. Watch Grafana and Rollouts. |
| 3. Git is the boss (no internet needed) | `scripts/demo3.sh` | Step A: Git says 5 pods, so the cluster makes 5. Press Enter. Step B: someone sets 1 pod by hand, and Argo CD puts it back to 5. |

**Notes for the presenter**
- Demo 1: build and deploy run only after the tests pass, and only on `main`.
- Demo 2: the bad change is still in Git after the demo. `reset.sh` removes it.
- Demo 2: the update says "5%", but the new pod gets about 1 in 4 requests (1 new pod next to 3 old ones).

## Useful commands

| Command | What it does |
|---|---|
| `scripts/reset.sh` | Goes back to the start. Takes less than 2 minutes. |
| `git pull && scripts/setup.sh` | Gets the newest version. |
| `scripts/teardown.sh` | Deletes the cluster. |

## When something goes wrong

| Problem | What to do |
|---|---|
| A demo is stuck | Run `scripts/reset.sh`, then the demo again. |
| It still does not work | Run `scripts/setup.sh` again. |
| Nothing works, and you have time | Run `scripts/teardown.sh`, then `scripts/setup.sh`. |
| "Still not found" after installing tools | Close the terminal, open a new one (on Windows: Git Bash), and run `scripts/setup.sh` again. |
| "Docker did not start" | Open Docker Desktop and accept its terms. You do not need to sign in. On Windows, say yes if it asks to install WSL, and restart if it asks. Then run setup again. |
| `$'\r': command not found` (Windows) | Delete the folder and clone it again with the commands above. |
| A port error on Windows | Restart the computer, then run setup again. |
| Demo 1: GitHub says workflows are disabled | Open the Actions page of your fork and click the green button once. |
| On stage, with no time | Play your recording of the demo. |

Tip: before the talk, record each demo once (Mac: Cmd+Shift+5, Windows: Win+Alt+R, Linux: OBS).

## What is inside

| Folder | What is in it |
|---|---|
| `app/` | The price app (Python, Django) and its Dockerfile |
| `.github/` | The CI: lint, tests, build, security scan, signing |
| `deploy/` | The Kubernetes files. Argo CD watches this folder. |
| `argocd/` | The Argo CD settings |
| `scripts/` | Setup, demos, reset, teardown, and the tool installer |

A small Git server runs inside the cluster. This is why demos 2 and 3 work without internet.

## Safety

- No passwords are saved in Git. They are made on your laptop and stay in the cluster.
- The CI has the smallest rights it needs. It can never reach your laptop or your cluster.
- Every image is scanned for security problems and signed.
- The app does not run as root, and it cannot change its own files.
- All links work only on your laptop (127.0.0.1), not on your network.
- Tools are installed only from winget or Homebrew, and only after you say yes.
- Your other clusters are safe. The scripts always use the `devops-workshop` cluster.
- Only for this demo, not for real use: Argo CD uses plain HTTP, and the Git server has no password.
