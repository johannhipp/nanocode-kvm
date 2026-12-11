# nanocode-kvm

A hardened, single-operator **Kubernetes + Kata Containers (QEMU/KVM)** deployment template for running autonomous [nanocode](https://nanocode.xyz) CLI sessions on bare-metal or KVM-capable Linux servers you control.

```text
Workstation (Tailscale / SSH)
   └── kubectl exec / tmux
         └── Kubernetes StatefulSet (Kata Containers · kata-qemu KVM microVM)
               ├── Hardened non-root pod (read-only rootfs, drop ALL, tini PID 1, no SA token)
               ├── Persistent /workspace PVC (sessions, repos, runs, home)
               ├── Native nanocode CLI (model, provider & harness agnostic)
               └── Egress-only NetworkPolicy (cluster DNS :53 + public HTTPS :443 only;
                   host, k8s API, Tailnet/CGNAT & RFC1918 explicitly denied)
```

---

## Scope & Intended Use

### What this is built for
* **Bare-metal or KVM-capable servers where you have full root control** (e.g., Hetzner dedicated/cloud KVM servers, home lab servers, or self-hosted single-node k3s clusters).
* **Long-running, autonomous single-operator agent work:** multi-hour public-source research, isolated repository hillclimbs, browser/database verification, and iterative test loops where the agent needs a real Linux filesystem, compilers, `tmux`, and optional tools (Node, Python, Chromium, PostgreSQL).
* **Strong host & network containment without serverless walls:** no 128 MiB isolate RAM cap, no 5-minute function timeout, and no per-turn platform fees—while still keeping the host kernel, cluster API, and private LAN/Tailnet off-limits.
* **Complete stack agnosticism:** no hardcoded model, harness, provider, DNS implementation (works with CoreDNS, kube-dns, Unbound, etc.), or storage provisioner.

### What this is *not* built for
* **Multi-tenant SaaS or web app backends:** If you are embedding `nanocode` into a multi-user product with HTTP/SSE APIs and mid-turn crash replay, use the official `nanocode-ts` Wasm guides for [Cloudflare Workers](https://nanocode.xyz/docs/guides/workers) or [Vercel Functions](https://nanocode.xyz/docs/guides/vercel). (This sandbox can still act as an outbound `nc hand` executor for those—see [docs/remote-hand.md](docs/remote-hand.md).)
* **Shared VPSes without `/dev/kvm`:** Kata QEMU requires hardware virtualization (`/dev/kvm`).
* **Handling production secrets or private production data:** Because the guest has outbound public HTTPS (`443`) to call model APIs and fetch docs, never copy production secrets, SSH keys, or sensitive data into `/workspace`.

---

## How It Compares to Official Nanocode Deployments

| Aspect | `nanocode-kvm` (This Repo) | Official Cloudflare Workers | Official Vercel Functions |
| :--- | :--- | :--- | :--- |
| **Runtime** | Native `nanocode` CLI inside a Kata QEMU microVM | `nanocode-ts` Wasm inside Durable Objects | `nanocode-ts/vercel` Wasm on Vercel Workflow |
| **Tool execution** | Local shell, filesystem, git, optional Chromium/Postgres | No local shell; uses Remote Hands (`nc hand`) or host tools | No local shell; uses Remote Hands or `HostTool`s |
| **Durability** | Local session files on PVC + `tmux` + `--resume` loops | Co-located Durable Object SQLite (GateLog) + auto-replay | Workflow steps replayed into in-memory `node:sqlite` |
| **Limits** | Bounded only by your server's CPU/RAM/PVC | 128 MiB isolate ceiling | 300s function cap; Workflow step/event caps (rotation) |
| **Target use** | Single-operator bare-metal workstation & autonomous loops | Multi-tenant edge agents & web apps | Multi-tenant Next.js / Vercel apps |

---

## Quickstart

### Prerequisites
* A Linux host with `/dev/kvm`, Kubernetes (e.g., k3s), Kata Containers (`kata-qemu` `RuntimeClass`), a default `StorageClass`, and a policy-enforcing CNI (Cilium recommended; standard Kubernetes `NetworkPolicy` also supported).
* See [docs/host-setup.md](docs/host-setup.md) for bare-metal setup steps.

### 1. Build and import the sandbox image
```bash
# Fast amd64 build from official nanocode-cli GitHub releases (SHA256 verified):
make build IMAGE=docker.io/library/nanocode-kvm:local

# Optional extras (Node + Python are enabled by default):
make build IMAGE=docker.io/library/nanocode-kvm:local WITH_CHROMIUM=1 WITH_POSTGRES=1

# Or build from source on any architecture (including arm64) or pinned commit:
make build TARGET=source NANOCODE_GIT_REF=<commit-sha> IMAGE=docker.io/library/nanocode-kvm:local

# Import into local k3s/containerd (or push to your own container registry):
make import IMAGE=docker.io/library/nanocode-kvm:local
```

### 2. Customize and deploy your overlay
Copy `k8s/overlays/example-custom` to your own overlay (keep `k8s/base/` untouched) and adjust image, storage class/size, CPU/RAM limits, and CNI choice (`../cilium` or `../standard-netpol`):

```bash
cp -r k8s/overlays/example-custom k8s/overlays/local
# Edit k8s/overlays/local/kustomization.yaml and patches/*.yaml as needed
kubectl apply -k k8s/overlays/local
kubectl -n nanocode rollout status statefulset/nanocode --timeout=180s
```

### 3. Verify egress isolation and pod hardening
```bash
./scripts/nanocode-ctl verify-egress
```
Confirm every check passes before authenticating or running jobs. See [docs/security-model.md](docs/security-model.md).

### 4. Configure your client & sign in to your provider
```bash
mkdir -p ~/.config/nanocode-kvm
cp templates/config.env.example ~/.config/nanocode-kvm/config.env
chmod 600 ~/.config/nanocode-kvm/config.env
# Edit ~/.config/nanocode-kvm/config.env with your SSH host / namespace / output dir

# Optional: copy global guest rules into the persistent PVC
kubectl -n nanocode cp templates/AGENTS.md nanocode-0:/workspace/home/.nanocode/AGENTS.md

# Enter the guest, sign in with your chosen provider, and set any defaults:
./scripts/nanocode-ctl shell
nc                 # inside nc: /login <provider>, or configure API/gateway env
nc default         # optionally save your preferred harness/model/thinking level
```

---

## Best-Practice Templates

| File | Purpose |
| :--- | :--- |
| [templates/AGENTS.md](templates/AGENTS.md) | Global guest rules (`/workspace/home/.nanocode/AGENTS.md`) enforcing workspace boundaries, no secrets, checkpointing, and real verification. |
| [templates/BRIEF.md](templates/BRIEF.md) | Bounded task brief format (goal, scope, verification commands, deadline, stop condition, `NOTES.md` + `REPORT.md`). |
| [templates/loop-driver.sh](templates/loop-driver.sh) | Multi-pass driver loop that reuses a single durable `nanocode` session ID across `--resume` passes with a `STOP` sentinel and deadline. |
| [templates/config.env.example](templates/config.env.example) | Local workstation config (`~/.config/nanocode-kvm/config.env`) used by `scripts/nanocode-ctl` and the delegation skill. |
| [k8s/overlays/example-custom/](k8s/overlays/example-custom/) | Starting Kustomize overlay for storage, resources, image, and optional env flags. |

---

## Day-to-Day Usage

```bash
# Check pod status, active tmux sessions, and PVC disk usage
./scripts/nanocode-ctl status

# Attach to or create a persistent tmux session (wakes the pod if parked)
./scripts/nanocode-ctl attach my-topic

# Inside the pod, run a logged single-concurrency headless pass (model/flags agnostic):
cd /workspace/projects/my-topic
nanocode-task 'Read BRIEF.md, complete pass 1, and checkpoint to NOTES.md.'

# Or run a multi-pass loop in tmux:
MAX_PASSES=6 ./loop-driver.sh --working-state-budget 48000

# Retrieve a finished report locally:
./scripts/nanocode-ctl pull /workspace/projects/my-topic/REPORT.md ./outputs/my-topic.md

# Park the sandbox when idle (scales StatefulSet to 0; retains PVC & sessions):
./scripts/nanocode-ctl park
```

---

## Agent Skills

This repository ships two composable [Agent Skills](skills/) so coding agents can both **bootstrap** the sandbox and **delegate** work to it without hardcoding personal infrastructure details:

1. **[`skills/nanocode-kvm`](skills/nanocode-kvm/SKILL.md)** — Setup & operations skill. Checks whether `nanocode-kvm` is already installed, walks through KVM/Kubernetes/Kata/CNI verification, deploys your Kustomize overlay, runs `verify-egress`, writes `~/.config/nanocode-kvm/config.env`, and recommends either using `nanocode-kvm-delegate` or generating a bespoke local delegation skill tailored to your server.
2. **[`skills/nanocode-kvm-delegate`](skills/nanocode-kvm-delegate/SKILL.md)** — Generic delegation skill. Reads `~/.config/nanocode-kvm/config.env`, creates isolated `/workspace/projects/<slug>` directories and `tmux` sessions, runs `nanocode-task` / `--resume` loops, and pulls verified `REPORT.md` artifacts.

Install both skills with:

```bash
npx skills add <owner>/nanocode-kvm
```

---

## Operational Notes

* **Zombie reaping:** The container runs `tini` as PID 1 so short-lived child processes (`git`, test runners, headless Chromium) are reaped cleanly during multi-hour loops.
* **Disk hygiene:** Periodically prune finished project directories, git worktrees (`git worktree prune`), and old `/workspace/runs/*` logs so the persistent volume does not fill up.
* **License:** [MIT](LICENSE).
