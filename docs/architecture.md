# Architecture & Repository Layout

`nanocode-kvm` packages the native [nanocode](https://nanocode.xyz) CLI inside a Kata Containers (`kata-qemu`) microVM on bare-metal Kubernetes.

## Components

- **`docker/Dockerfile`** — Hardened non-root guest image with `tini` as PID 1, a prebuilt SHA256-verified `release` target, a `source` target for any architecture, and opt-in `WITH_NODE`, `WITH_PYTHON`, `WITH_CHROMIUM`, and `WITH_POSTGRES` build args.
- **`k8s/base/`** — Restricted PSA namespace (`nanocode`), non-preempting `PriorityClass` (`-100`), headless `Service`, retained `/workspace` PVC, and `kata-qemu` `StatefulSet`.
- **`k8s/overlays/cilium/`** — Identity-aware `CiliumNetworkPolicy` allowing port `53` to `kube-system` (DNS-implementation agnostic) and `world` TCP `443`, while denying `host`, `remote-node`, `kube-apiserver`, RFC1918, loopback, link-local, and CGNAT/Tailscale ranges.
- **`k8s/overlays/standard-netpol/`** — Standard Kubernetes `NetworkPolicy` equivalent for non-Cilium CNIs.
- **`k8s/overlays/example-custom/`** — Copyable starting overlay for customizing image, `StorageClass`, PVC size, CPU/RAM limits, and CNI base without editing `k8s/base/`.
- **`scripts/nanocode-ctl`** — Lifecycle helper for `status`, `wake`, `park`, `shell`, `tmux` `attach`, `pull`, and `verify-egress`, configured via `~/.config/nanocode-kvm/config.env`.
- **`scripts/nanocode-task`** — Single-concurrency (`flock`), timeout-bounded wrapper around `nanocode exec` that records `reply.md` and `trace.log` under `/workspace/runs/` and forwards all model, harness, thinking, and gateway flags unchanged.

## Best-Practice Templates

- **`templates/AGENTS.md`** — Global guest instructions loaded from `$NANOCODE_HOME/AGENTS.md` (workspace boundaries, no production secrets, `NOTES.md`/`REPORT.md` checkpointing, real verification).
- **`templates/BRIEF.md`** — Bounded task brief with goal, scope, verification criteria, stop condition, and required outputs.
- **`templates/loop-driver.sh`** — Multi-pass `--resume` driver reusing one durable session ID across passes, with a `STOP` sentinel and optional wall-clock deadline.
- **`templates/config.env.example`** — Local workstation config template for `scripts/nanocode-ctl` and `skills/nanocode-kvm-delegate`.

## Skills

- **`skills/nanocode-kvm/SKILL.md`** — Bootstraps and verifies the sandbox on a bare-metal host, confirms provider sign-in works inside the guest, and configures local delegation.
- **`skills/nanocode-kvm-delegate/SKILL.md`** — Delegates bounded research or engineering jobs using `~/.config/nanocode-kvm/config.env`, manages `tmux` + `--resume` runs, and pulls verified `REPORT.md` artifacts.
