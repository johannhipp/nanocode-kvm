<h1 align="center">nanocode-kvm</h1>

<p align="center">
  <a href="docs/host-setup.md">Host Setup</a> · <a href="docs/security-model.md">Security Model</a> · <a href="skills/nanocode-kvm/SKILL.md">Setup Skill</a> · <a href="skills/nanocode-kvm-delegate/SKILL.md">Delegation Skill</a>
</p>

[nanocode](https://nanocode.xyz) agents on bare-metal Kubernetes in a Kata Containers (QEMU/KVM) microVM: one hardened pod with a persistent `/workspace` volume, outbound HTTPS-only egress, lifecycle scripts, best-practice templates, and agent skills.

<p align="center">
  <img alt="Workstation connects over SSH and kubectl exec to a Kata QEMU microVM pod running nanocode with a persistent workspace PVC and outbound 443-only egress" src="assets/sandbox.svg" />
</p>

- **KVM-isolated.** The pod runs inside its own Kata QEMU microVM with a read-only root filesystem, non-root user, dropped capabilities, `tini` PID 1 zombie reaping, and no Kubernetes service-account token.
- **Egress-locked.** Zero inbound ingress. Outbound traffic is limited to cluster DNS and public HTTPS (`443`), while the host, Kubernetes API, cloud metadata, RFC1918 ranges, and CGNAT/Tailnet are denied.
- **Native CLI, stock defaults.** Runs the native `nanocode` binary alongside a real Linux filesystem, `tmux`, and optional local toolchains—with no hardcoded model, harness, provider, DNS implementation, or storage class.
- **Skill-driven.** Ships setup and delegation skills so your coding agent handles host checks, deployment, egress verification, provider sign-in, and multi-hour task runs end to end.

## Scope

Built for **single-operator bare-metal or KVM-capable servers** where you hold full root control (dedicated bare metal, KVM cloud servers, or a home-lab Kubernetes node) and want a contained workspace for long-running research, isolated repository hillclimbs, browser checks, or local database tests without exposing your workstation, host kernel, or private network.

Not built for multi-tenant web backends or VPSes without `/dev/kvm`. For multi-user edge or serverless apps with HTTP/SSE streaming and automatic mid-turn crash replay, use [durable-cloudflare](https://github.com/nanocodexyz/durable-cloudflare) or [durable-vercel](https://github.com/nanocodexyz/durable-vercel). Because the sandbox allows outbound TCP `443`, never place production credentials or private production data in `/workspace`.

## Architecture

- **`docker/Dockerfile`**: Hardened non-root guest image (`tini` PID 1) with a prebuilt `release` target (SHA256-verified) and a `source` target for any architecture, plus opt-in Node, Python, Chromium, and PostgreSQL toolchains.
- **`k8s/base/`**: Restricted PSA namespace, non-preempting `PriorityClass`, headless `Service`, retained `/workspace` PVC, and `kata-qemu` `StatefulSet`.
- **`k8s/overlays/cilium/`**: Identity-aware `CiliumNetworkPolicy` allowing port `53` to `kube-system` (DNS-implementation agnostic) and `world` TCP `443`, with explicit denies for host, cluster API, and private CIDRs.
- **`k8s/overlays/standard-netpol/`**: Standard Kubernetes `NetworkPolicy` equivalent for non-Cilium CNIs.
- **`k8s/overlays/example-custom/`**: Starting overlay for customizing image, StorageClass, PVC size, CPU/RAM limits, and CNI choice without editing `k8s/base/`.
- **`scripts/nanocode-ctl`**: Host/workstation lifecycle wrapper for status, wake, park, shell, `tmux` attach, report retrieval, and the egress/hardening self-test.
- **`scripts/nanocode-task`**: Single-concurrency (`flock`), timeout-bounded wrapper around `nanocode exec` that saves `reply.md` and `trace.log` under `/workspace/runs/` and forwards all model, harness, thinking, and gateway flags unchanged.
- **`templates/`**: Ready-to-use `AGENTS.md`, `BRIEF.md`, multi-pass `--resume` `loop-driver.sh`, and local `config.env.example`.
- **`skills/`**: [`nanocode-kvm`](skills/nanocode-kvm/SKILL.md) for guided setup and verification, and [`nanocode-kvm-delegate`](skills/nanocode-kvm-delegate/SKILL.md) for delegating bounded multi-pass jobs.

## Setup

Add the [`nanocode-kvm`](skills/nanocode-kvm/SKILL.md) skill to your coding agent and ask it to set up `nanocode-kvm` on your server. The skill takes care of the full lifecycle in order:

1. Verifies bare-metal prerequisites on your host (`/dev/kvm`, Kubernetes, a Kata QEMU `RuntimeClass`, a policy-enforcing CNI, and a `StorageClass`).
2. Builds the guest image with whichever optional toolchains you want, creates a site-specific Kustomize overlay, and deploys the `StatefulSet` and network policy.
3. Runs the egress and hardening self-test inside the pod to confirm public HTTPS works while plain HTTP, private networks, metadata endpoints, the Kubernetes API server, and rootfs writes are blocked.
4. Copies the global guest instructions template, walks you through signing in to your chosen model provider inside the sandbox (and optionally saving defaults), and verifies a real authenticated session succeeds before continuing.
5. Saves your local connection config (`~/.config/nanocode-kvm/config.env`) and sets up daily delegation—either via the bundled [`nanocode-kvm-delegate`](skills/nanocode-kvm-delegate/SKILL.md) skill or by generating a local skill tailored to your server.

The same egress-only pod can also dial out over `wss://` as a remote execution hand for a Cloudflare or Vercel brain; see [Remote Hand](docs/remote-hand.md). `DECISIONS.md` records what each design choice established.

## License

[MIT](LICENSE).
