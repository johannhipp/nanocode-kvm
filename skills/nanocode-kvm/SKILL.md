---
name: nanocode-kvm
description: Set up, verify, and operate a hardened Kubernetes + Kata QEMU (KVM) nanocode sandbox on a bare-metal or KVM-capable Linux server you control. Use when bootstrapping nanocode-kvm, checking host prerequisites, verifying egress isolation, ensuring provider login works inside the guest, or wiring up local delegation.
---

# nanocode-kvm

Sets up and verifies a single-operator `nanocode` sandbox running inside a Kata Containers QEMU microVM on a bare-metal Kubernetes host. Stays agnostic to the user's model, harness, provider, DNS implementation, and storage class.

To install this skill, add `johannhipp/skills` via `npx skills add johannhipp/skills`, or copy this file to `.agents/skills/nanocode-kvm/SKILL.md`, `.claude/skills/nanocode-kvm/SKILL.md`, or `~/.codex/skills/nanocode-kvm/SKILL.md`.

## Bootstrap the repository and CLI

If you are not already inside a `nanocode-kvm` checkout (`k8s/base/statefulset.yaml` and `scripts/nanocode-ctl` absent from `$PWD`), clone or update the repository locally and put `nanocode-ctl` on `$PATH`:

```sh
REPO="${NANOCODE_KVM_REPO:-$HOME/.local/share/nanocode-kvm}"
if [ -d "$REPO/.git" ]; then
  git -C "$REPO" pull --ff-only
else
  mkdir -p "$(dirname "$REPO")"
  git clone https://github.com/johannhipp/nanocode-kvm "$REPO"
fi
mkdir -p "$HOME/.local/bin"
ln -sf "$REPO/scripts/nanocode-ctl" "$HOME/.local/bin/nanocode-ctl"
```

Confirm `nanocode-ctl` resolves on `$PATH` (if `~/.local/bin` is not in `$PATH`, tell the user or invoke `"$REPO/scripts/nanocode-ctl"`).

## Check existing state first

Before deploying anything, check whether `~/.config/nanocode-kvm/config.env` exists or a `nanocode` StatefulSet is already running on the target host:

```sh
test -f ~/.config/nanocode-kvm/config.env && cat ~/.config/nanocode-kvm/config.env
nanocode-ctl status
```

If the sandbox is already running and verified, skip setup and hand off to `nanocode-delegate` (or the user's local delegation skill).

## Verify host prerequisites

Connect to the target Linux server over trusted SSH (`-o StrictHostKeyChecking=yes`) or run locally on the host. Confirm all four before deploying (details in `$REPO/docs/guide.md`):

1. **KVM virtualization:** `/dev/kvm` exists and CPU virtualization (`vmx` or `svm`) is enabled. If missing, stop and tell the user; Kata QEMU requires KVM.
2. **Kubernetes & Kata RuntimeClass:** `kubectl get nodes` succeeds and `kubectl get runtimeclass kata-qemu` (or another Kata runtime class) exists. On k3s, containerd lives under `/var/lib/rancher/k3s/agent/etc/containerd/`, so install Kata via Helm with `--set k8sDistribution=k3s` (`oci://ghcr.io/kata-containers/kata-deploy-charts/kata-deploy`) rather than generic `kata-deploy.yaml`.
3. **Policy-enforcing CNI:** Check `kubectl get crd ciliumnetworkpolicies.cilium.io`.
   - When installing Cilium on a single-node server, pass `--set operator.replicas=1` (and `KUBECONFIG=/etc/rancher/k3s/k3s.yaml` on k3s) so the second operator replica does not stay `Pending`. Use `k8s/overlays/cilium`.
   - Without Cilium, confirm the installed CNI enforces egress `NetworkPolicy` and use `k8s/overlays/standard-netpol`.
   - Do not hardcode CoreDNS pod labels—both overlays allow port 53 to `kube-system`. Adjust the namespace label only if the cluster hosts DNS in another namespace.
4. **StorageClass:** Check `kubectl get storageclass` for a default provisioner and confirm whether it supports `ReadWriteOncePod` (override `accessModes` to `ReadWriteOnce` in the overlay if not).

## Build and deploy on the target host

Ask the user which optional toolchains they want (`WITH_NODE`, `WITH_PYTHON`, `WITH_CHROMIUM`, `WITH_POSTGRES`) and whether they want a local build on the Linux host or a prebuilt registry image.

- **Never run `make build` / `make import` on a macOS or cross-arch workstation targeting a remote Linux server.** Clone or sync `$REPO` onto the target Linux server (e.g. `/opt/nanocode-kvm`) and run the build and import **on the Linux host**, detecting whichever container builder is installed (`docker`, `podman`, or `nerdctl`):
  ```sh
  BUILDER="$(command -v docker || command -v podman || command -v nerdctl)"
  make build BUILDER="$BUILDER" IMAGE=docker.io/library/nanocode-kvm:local TARGET=release WITH_CHROMIUM=0 WITH_POSTGRES=0
  make import BUILDER="$BUILDER" IMAGE=docker.io/library/nanocode-kvm:local
  ```
  Use `TARGET=source` on arm64 Linux hosts or for a pinned git ref. If the server has no container builder installed, either install one or build/push to a registry accessible from the node.
- Copy `k8s/overlays/example-custom` to `k8s/overlays/local` (do not edit `k8s/base/`). Set the image name/tag, `imagePullPolicy`, CNI base (`../cilium` or `../standard-netpol`), resource limits, and any `storageClassName` or `accessModes` patch.
- Apply and wait for readiness:
  ```sh
  kubectl apply -k k8s/overlays/local
  kubectl -n nanocode rollout status statefulset/nanocode --timeout=180s
  ```

## Verify isolation

Write `~/.config/nanocode-kvm/config.env` (`chmod 600`) from `$REPO/templates/config.env.example` with the user's SSH host, namespace, StatefulSet/pod name, and local output directory, then run the egress and hardening self-test:

```sh
nanocode-ctl verify-egress
```

Every check must pass: public HTTPS (`443`) reachable; plain HTTP (`80`), cloud metadata (`169.254.169.254`), RFC1918 private ranges, and the Kubernetes API server blocked; no ServiceAccount token mounted; root filesystem read-only. If any check fails, stop and fix CNI enforcement before continuing.

## Authenticate and verify login (required)

Setup is not complete until the user has signed in to a model provider inside the guest and a live authenticated session succeeds. Never hardcode a model, harness, or credentials in manifests.

1. Copy `$REPO/templates/AGENTS.md` to `/workspace/home/.nanocode/AGENTS.md` inside the pod (tailor the tooling list if Chromium or PostgreSQL was enabled).
2. **Do not try to drive `nc`'s interactive OAuth TUI through a non-TTY agent shell tool.** Print the exact commands for the user to run in their own terminal:
   - Run `nanocode-ctl shell`
   - Run `nc`, complete `/login <provider>` (or configure their API/gateway environment), and optionally save defaults with `nc default`
3. Wait for the user to confirm sign-in, then verify authentication non-interactively inside the guest (e.g. run `nc exec --ephemeral "Reply with OK"` inside `/workspace/projects` via `kubectl exec`). If it fails, help the user resolve login before finishing setup.

## Wire up delegation

Once `verify-egress` and the authenticated smoke test both pass, ask the user how they want to delegate day-to-day jobs:

- **Use `nanocode-delegate` directly** — reads `~/.config/nanocode-kvm/config.env` and works out of the box with zero hardcoded host details.
- **Generate a site-specific local skill** (e.g. `~/.agents/skills/nanocode/SKILL.md`) — useful if they want a short personal slash command and server-specific notes. Offer to write it from their verified `config.env`.

## Rules

- Never bypass SSH host-key checks (`StrictHostKeyChecking=yes`).
- Never store production credentials or private production data inside the guest.
- Never report setup complete until both `verify-egress` and a real authenticated provider turn pass.
- Do not hardcode models, providers, CoreDNS labels, or storage classes into shared manifests.
