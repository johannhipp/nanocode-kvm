---
name: nanocode-kvm
description: Install, verify, and operate a hardened Kubernetes + Kata QEMU (KVM) nanocode sandbox on a bare-metal or KVM-capable Linux server you control. Use when setting up nanocode-kvm from scratch, checking host prerequisites, verifying egress isolation, or generating a user-specific delegation config or skill.
---

# Nanocode KVM Setup & Operations

Use this skill to bootstrap or maintain a single-operator `nanocode` sandbox running inside a Kata Containers QEMU microVM on a bare-metal or KVM-capable Kubernetes host. Stay completely agnostic to the user's model, provider, DNS implementation, and storage backend.

## 1. Check Existing State First

Before installing anything, check if `~/.config/nanocode-kvm/config.env` already exists or if a `nanocode` StatefulSet is already running on the target cluster:

```bash
test -f ~/.config/nanocode-kvm/config.env && cat ~/.config/nanocode-kvm/config.env
./scripts/nanocode-ctl status
```

If it is already running and healthy, skip installation and use the `nanocode-kvm-delegate` skill (or the user's local delegation skill) to run jobs.

## 2. Verify Bare-Metal / KVM Prerequisites

On the target Linux host (via trusted SSH with `StrictHostKeyChecking=yes`, or locally on the host):

1. **KVM virtualization:** Confirm `/dev/kvm` exists and CPU virtualization (`vmx`/`svm`) is enabled. If unavailable, stop and ask the user whether they want to use a different host or accept a non-VM runtime fallback.
2. **Kubernetes & RuntimeClass:** Confirm `kubectl get nodes` succeeds and `kubectl get runtimeclass kata-qemu` (or another Kata runtime class) exists. See `docs/host-setup.md` if k3s or Kata Containers needs to be installed first.
3. **Policy-enforcing CNI:** Check whether Cilium (`kubectl get crd ciliumnetworkpolicies.cilium.io`) is installed.
   - If Cilium is present, use `k8s/overlays/cilium` (recommended).
   - Otherwise, confirm the cluster CNI enforces egress `NetworkPolicy` and use `k8s/overlays/standard-netpol`.
   - Do not assume CoreDNS pod labels; both overlays allow port 53 to `kube-system`. Adjust the namespace label only if the user's cluster runs DNS in another namespace.
4. **StorageClass:** Check `kubectl get storageclass` to see whether a default StorageClass exists and whether it supports `ReadWriteOncePod` (fall back to `ReadWriteOnce` in the overlay if needed).

## 3. Build Image & Customize Overlay

Ask the user which optional toolchains they want baked into the guest image (`WITH_NODE`, `WITH_PYTHON`, `WITH_CHROMIUM`, `WITH_POSTGRES`) and whether to use the fast prebuilt `release` target (amd64) or build from `source` (any arch / pinned git ref).

1. Build the image (and import into containerd/k3s or push to their registry):
   ```bash
   make build IMAGE=<image:tag> TARGET=release WITH_CHROMIUM=0 WITH_POSTGRES=0
   make import IMAGE=<image:tag>   # for local k3s/containerd
   ```
2. Copy `k8s/overlays/example-custom` to a site-specific overlay (e.g. `k8s/overlays/local`) and set:
   - The image name/tag and `imagePullPolicy`
   - Optional `storageClassName`, `accessModes`, and PVC size
   - CPU/memory limits suited to the host
   - Base overlay (`../cilium` or `../standard-netpol`)
3. Apply and wait for readiness:
   ```bash
   kubectl apply -k k8s/overlays/local
   kubectl -n nanocode rollout status statefulset/nanocode --timeout=180s
   ```

## 4. Verify Hardening & Egress Isolation (Required)

Never skip verification. Run:

```bash
./scripts/nanocode-ctl verify-egress
```

All checks must pass: public HTTPS (`443`) works; plain HTTP (`80`), cloud metadata (`169.254.169.254`), private RFC1918 ranges, and the Kubernetes API server are blocked; no ServiceAccount token is mounted; root filesystem is read-only. If any check fails, diagnose CNI policy enforcement before putting the guest into use.

## 5. First-Boot Authentication & Guest Defaults

Do not hardcode a model, provider, or credentials in manifests. Have the user authenticate interactively inside the guest so credentials stay persisted only on the PVC under `$NANOCODE_HOME` (`/workspace/home/.nanocode`):

1. Copy `templates/AGENTS.md` to `/workspace/home/.nanocode/AGENTS.md` (customized for any local toolchains installed in the image).
2. Instruct the user to enter the guest (`./scripts/nanocode-ctl shell`), run `nc`, and authenticate with their chosen provider (`/login ...`) or configure API/gateway env vars, then optionally save their preferred defaults via `nc default`.

## 6. Wire Up Daily Delegation

Once installation and `verify-egress` succeed:

1. Create `~/.config/nanocode-kvm/config.env` (`chmod 600`) from `templates/config.env.example` with the user's verified `NANOCODE_SSH_HOST`, `NANOCODE_NAMESPACE`, `NANOCODE_POD`, and `NANOCODE_OUTPUT_DIR`.
2. Recommend one of two delegation setups (and set up whichever the user prefers):
   - **Use the bundled `nanocode-kvm-delegate` skill** — reads `~/.config/nanocode-kvm/config.env` directly and works out of the box with zero hardcoded host details.
   - **Generate a tailored local delegation skill** (e.g., `~/.agents/skills/nanocode/SKILL.md`) — useful if the user wants custom local conventions, extra host-specific rules, or a short personal slash command bound to this server.
