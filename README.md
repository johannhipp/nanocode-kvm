<h1 align="center">nanocode-kvm</h1>

<p align="center">
  <a href="skills/nanocode-kvm/SKILL.md">Setup Skill</a> · <a href="skills/nanocode-kvm-delegate/SKILL.md">Delegation Skill</a> · <a href="docs/architecture.md">Architecture</a> · <a href="docs/host-setup.md">Host Setup</a>
</p>

[nanocode](https://nanocode.xyz) agents on bare-metal Kubernetes in a Kata Containers (QEMU/KVM) microVM: one hardened pod with a persistent workspace, outbound HTTPS-only egress, and agent skills that handle setup and delegation.

<p align="center">
  <img alt="Workstation connects over SSH and kubectl exec to a Kata QEMU microVM pod running nanocode with a persistent workspace PVC and outbound 443-only egress" src="assets/sandbox.svg" />
</p>

- **KVM-isolated.** The pod runs inside its own Kata QEMU microVM with a read-only root filesystem, dropped capabilities, `tini` PID 1, and no Kubernetes service-account token.
- **Egress-locked.** Zero inbound ingress. Outbound traffic is limited to cluster DNS and public HTTPS (`443`), with the host, Kubernetes API, cloud metadata, and private networks denied.
- **Stock nanocode.** Runs the native `nanocode` CLI on a retained `/workspace` PVC with no hardcoded model, harness, provider, DNS implementation, or storage class.

## Setup

Add [`skills/nanocode-kvm`](skills/nanocode-kvm/SKILL.md) to your coding agent and ask it to set up `nanocode-kvm` on your server. The skill checks host prerequisites, builds and deploys your overlay, verifies egress isolation, makes sure you sign in to your chosen model provider inside the guest, and wires up [`skills/nanocode-kvm-delegate`](skills/nanocode-kvm-delegate/SKILL.md) (or a local skill tailored to your host).

## Intent

Built for single-operator bare-metal or KVM-capable servers where you have full control and want a contained Linux workspace for long-running research, isolated repository hillclimbs, or local browser and database checks. Not built for multi-tenant web backends or VPSes without `/dev/kvm`—for those, use [durable-cloudflare](https://github.com/nanocodexyz/durable-cloudflare) or [durable-vercel](https://github.com/nanocodexyz/durable-vercel). Because outbound TCP `443` is open, never put production secrets or private production data in `/workspace`.

[Architecture](docs/architecture.md), [Host Setup](docs/host-setup.md), [Security Model](docs/security-model.md), and [Remote Hand](docs/remote-hand.md) cover the details; `DECISIONS.md` records what each choice established.

## License

[MIT](LICENSE).
