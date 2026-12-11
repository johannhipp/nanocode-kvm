# Decisions

## Kata QEMU microVM boundary on bare metal

2026-12-11: the base `StatefulSet` pins `runtimeClassName: kata-qemu` with Pod Security Admission `restricted`, `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`, `capabilities.drop: [ALL]`, `automountServiceAccountToken: false`, `enableServiceLinks: false`, and a non-preempting `PriorityClass` (`-100`). Rather than weakening isolation to support non-KVM shared VPSes, the scope is explicitly bare-metal and KVM-capable hosts where the operator controls `/dev/kvm`.

## `tini` as PID 1 instead of bare `sleep infinity`

2026-12-11: long-running multi-hour loops spawn hundreds of short-lived `git`, test-runner, and headless browser subprocesses. Under bare `sleep infinity` as PID 1, reparented children accumulate as defunct zombies over multi-hour runs. The Dockerfile sets `ENTRYPOINT ["/usr/bin/tini", "--"]` so orphaned processes are reaped automatically.

## DNS-implementation-agnostic egress policies

2026-12-11: neither network policy overlay selects CoreDNS pod labels (`k8s-app: kube-dns`). Both `k8s/overlays/cilium` and `k8s/overlays/standard-netpol` allow TCP/UDP port `53` to the `kube-system` namespace and TCP `443` to public internet addresses while denying host, cluster API, metadata (`169.254.0.0/16`), RFC1918, loopback, and CGNAT/Tailscale (`100.64.0.0/10`) ranges. Clusters running CoreDNS, kube-dns, NodeLocal DNSCache, or Unbound in `kube-system` work without edits.

## Stock nanocode defaults and pass-through wrapper

2026-12-11: manifests and `scripts/nanocode-task` hardcode no model, harness, provider, or gateway. `nanocode-task` enforces single concurrency (`flock`), a bounded wall-clock timeout (default `90m`, matching `--time-limit 5400`), and per-run `reply.md`/`trace.log` capture under `/workspace/runs/`, while passing every model, thinking, tier, gateway, and `--resume` flag straight through to `nanocode exec`.

## Skill-driven setup with mandatory login verification

2026-12-11: the README stays free of manual configuration and sign-in shell sequences and delegates setup to `skills/nanocode-kvm/SKILL.md`. That skill requires both `nanocode-ctl verify-egress` and a verified authenticated provider turn inside the guest before writing `~/.config/nanocode-kvm/config.env` and handing off to `skills/nanocode-kvm-delegate/SKILL.md` (or a generated site-specific local skill).
