---
name: nanocode-kvm
description: Set up, verify, and operate a hardened Kubernetes + Kata QEMU (KVM) nanocode sandbox on a bare-metal or KVM-capable Linux server you control. Use when bootstrapping nanocode-kvm, checking host prerequisites, verifying egress isolation, ensuring provider login works inside the guest, or wiring up local delegation.
---

# nanocode-kvm

Sets up and verifies a single-operator `nanocode` sandbox running inside a Kata Containers QEMU microVM on a bare-metal Kubernetes host. Stays agnostic to the user's model, harness, provider, DNS implementation, and storage class.

To install this skill, copy this file to `.agents/skills/nanocode-kvm/SKILL.md`, `.claude/skills/nanocode-kvm/SKILL.md`, or `~/.codex/skills/nanocode-kvm/SKILL.md` (or add the repository with `npx skills add`).

## Check existing state first

Before creating anything, check whether `~/.config/nanocode-kvm/config.env` exists or a `nanocode` StatefulSet is already running on the target host:

```sh
test -f ~/.config/nanocode-kvm/config.env && cat ~/.config/nanocode-kvm/config.env
./scripts/nanocode-ctl status
```

If the sandbox is already running and verified, skip setup and hand off to `nanocode-kvm-delegate` (or the user's local delegation skill).

## Verify host prerequisites

Connect to the target server over trusted SSH (`-o StrictHostKeyChecking=yes`) or run locally on the host. Confirm all four before deploying:

1. **KVM virtualization:** `/dev/kvm` exists and CPU virtualization (`vmx` or `svm`) is enabled. If missing, stop and tell the user; Kata QEMU requires KVM.
2. **Kubernetes & Kata RuntimeClass:** `kubectl get nodes` succeeds and `kubectl get runtimeclass kata-qemu` (or another Kata runtime class) exists. Follow `docs/host-setup.md` if k3s or Kata Containers must be installed first.
3. **Policy-enforcing CNI:** Check `kubectl get crd ciliumnetworkpolicies.cilium.io`. Use `k8s/overlays/cilium` when Cilium is present; otherwise confirm the installed CNI enforces egress `NetworkPolicy` and use `k8s/overlays/standard-netpol`. Do not hardcode CoreDNS pod labels—both overlays allow port 53 to `kube-system`. Adjust the namespace label only if the cluster hosts DNS in a different namespace.
4. **StorageClass:** Check `kubectl get storageclass` for a default provisioner and confirm whether it supports `ReadWriteOncePod` (override `accessModes` to `ReadWriteOnce` in the overlay if not).

## Build and deploy

Ask the user which optional toolchains they want in the image (`WITH_NODE`, `WITH_PYTHON`, `WITH_CHROMIUM`, `WITH_POSTGRES`) and whether to use the `release` target (prebuilt amd64 binary) or `source` target (any architecture or pinned git ref).

1. Build the image and import it into the node's containerd (or push to the user's registry):
   ```sh
   make build IMAGE=<image:tag> TARGET=release WITH_CHROMIUM=0 WITH_POSTGRES=0
   make import IMAGE=<image:tag>
   ```
2. Copy `k8s/overlays/example-custom` to `k8s/overlays/local` (do not edit `k8s/base/`). Set the image name/tag, `imagePullPolicy`, CNI base (`../cilium` or `../standard-netpol`), resource limits, and any `storageClassName` or `accessModes` patch.
3. Apply and wait for readiness:
   ```sh
   kubectl apply -k k8s/overlays/local
   kubectl -n nanocode rollout status statefulset/nanocode --timeout=180s
   ```

## Verify isolation

Run the egress and hardening self-test immediately after rollout:

```sh
./scripts/nanocode-ctl verify-egress
```

Every check must pass: public HTTPS (`443`) reachable; plain HTTP (`80`), cloud metadata (`169.254.169.254`), RFC1918 private ranges, and the Kubernetes API server blocked; no ServiceAccount token mounted; root filesystem read-only. If any check fails, stop and fix CNI enforcement before continuing.

## Authenticate and verify login (required)

Setup is not complete until the user has signed in to a model provider inside the guest and verified a live session works. Never hardcode a model, harness, or credentials in manifests.

1. Copy `templates/AGENTS.md` to `/workspace/home/.nanocode/AGENTS.md` inside the pod (tailor the tooling list if Chromium or PostgreSQL was enabled).
2. Prompt the user to open an interactive shell in the sandbox (`./scripts/nanocode-ctl shell`), start `nc`, and complete authentication with their chosen provider (`/login <provider>`, or configure their gateway/API key environment) and optionally run `nc default` to save their preferred defaults.
3. Wait for the user to confirm sign-in, then verify authentication actually works inside the guest (confirm credentials exist under `/workspace/home/.nanocode` and run a tiny smoke check such as `nc exec --ephemeral "Reply with OK"` in `/workspace/projects`). If login fails or is missing, guide the user through completing it before finishing setup.

## Configure local delegation

Once isolation and login are both verified:

1. Write `~/.config/nanocode-kvm/config.env` (`chmod 600`) from `templates/config.env.example` with the user's verified SSH target, namespace, StatefulSet/pod name, and local output directory.
2. Ask the user how they want to delegate day-to-day jobs:
   - **Use `nanocode-kvm-delegate` directly** — reads `~/.config/nanocode-kvm/config.env` with zero hardcoded host details.
   - **Generate a site-specific local skill** (e.g., `~/.agents/skills/nanocode/SKILL.md`) — useful if they want a short custom slash command and server-specific notes. Offer to create it now from their verified config.

## Rules

- Never bypass SSH host-key checks (`StrictHostKeyChecking=yes`).
- Never store production credentials or private production data inside the guest.
- Never report setup complete until both `verify-egress` and a real authenticated provider check pass.
- Do not hardcode models, providers, CoreDNS labels, or storage classes into shared manifests.
