# Security Model & Threat Boundaries

`nanocode-kvm` is designed for running long-lived, autonomous coding and research agents on a server you own without exposing the host OS, your private network, or your Kubernetes cluster.

## Defense Layers

| Layer | Mechanism | What It Contains |
| :--- | :--- | :--- |
| **VM isolation** | Kata Containers (`runtimeClassName: kata-qemu`) | Separate guest Linux kernel per pod via hardware KVM. A kernel exploit or container escape stays inside the microVM. |
| **Pod hardening** | Restricted PSA, `runAsNonRoot: true` (`uid 1000`), `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`, `capabilities.drop: [ALL]`, `seccompProfile: RuntimeDefault` | Prevents privilege escalation and rootfs tampering inside the guest. Only `/workspace`, `/tmp`, and `/dev/shm` are writable. |
| **Cluster isolation** | `automountServiceAccountToken: false`, `enableServiceLinks: false`, `priorityClassName: nanocode-background` (`preemptionPolicy: Never`) | No Kubernetes API credentials mounted, no service env leakage, and sandbox pods can never preempt real workloads. |
| **Network isolation** | `CiliumNetworkPolicy` (or `NetworkPolicy`) | Zero inbound ingress. Egress restricted to cluster DNS (`53`) and public HTTPS (`443`). Explicit deny on `host`, `remote-node`, `kube-apiserver`, RFC1918, loopback, link-local/cloud metadata (`169.254.0.0/16`), and CGNAT/Tailscale (`100.64.0.0/10`). |
| **Process hygiene** | `tini` as PID 1, `umask 077`, `flock` + `timeout` in `nanocode-task` | Reaps zombie processes, prevents world-readable artifacts, serializes unattended passes, and bounds runaway loops. |

## Explicit Non-Goals & Caveats

1. **No protection against exfiltration over public HTTPS (`443`).** The guest must reach model APIs and public documentation over TCP `443`. Therefore, **never copy production secrets, private SSH keys, `.env` files, or sensitive customer data into `/workspace`**.
2. **Single-operator trust boundary.** All jobs in `/workspace/projects/<slug>` share one guest VM, one persistent volume, and one `$NANOCODE_HOME` auth store. Do not mix untrusted third-party users inside the same pod.
3. **DNS exfiltration awareness.** Standard DNS port `53` is allowed so the guest can resolve public hostnames. Treat everything inside `/workspace` as non-secret.

## Verifying Isolation After Deploy

Always run the built-in self-test after applying or modifying policies:

```bash
./scripts/nanocode-ctl verify-egress
```

It verifies that:
* Public HTTPS (`https://example.com`) succeeds.
* Plain HTTP (`port 80`) is blocked.
* Cloud metadata (`169.254.169.254`), private RFC1918 (`10.0.0.1`), and the Kubernetes API server are blocked.
* No ServiceAccount token is mounted.
* The root filesystem is read-only.
