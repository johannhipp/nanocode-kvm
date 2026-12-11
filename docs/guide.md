# Host Setup & Security Guide

Reference for the bare-metal prerequisites, isolation guarantees, and optional Remote Hand mode used by `nanocode-kvm`.

## Host Prerequisites

1. **KVM virtualization (`/dev/kvm`):** Kata Containers runs each pod inside a QEMU microVM. Confirm `/dev/kvm` exists and CPU virtualization (`vmx` or `svm`) is enabled on the host.
2. **Kubernetes:** Any distribution supporting `RuntimeClass` and egress network policies works (for a single-node bare-metal k3s install with Cilium: `INSTALL_K3S_EXEC="server --flannel-backend=none --disable-network-policy"`).
3. **Policy-enforcing CNI:**
   - **Cilium (recommended):** `cilium install && cilium status --wait`, paired with `k8s/overlays/cilium`.
   - **Standard `NetworkPolicy`:** Calico, Antrea, kube-router, etc., paired with `k8s/overlays/standard-netpol`. Verify your CNI actually enforces egress rules.
   - **DNS-agnostic:** Both overlays allow TCP/UDP port `53` to the `kube-system` namespace rather than hardcoding CoreDNS pod labels. Change that namespace label only if your cluster hosts DNS elsewhere.
4. **Kata Containers (`kata-qemu`):** Install `kata-deploy` and its `RuntimeClass` manifests so `kubectl get runtimeclass kata-qemu` succeeds.
5. **StorageClass:** `k8s/base/pvc.yaml` requests `32Gi` with `ReadWriteOncePod` and uses your cluster's default `StorageClass`. Override `storageClassName` or switch `accessModes` to `ReadWriteOnce` in your overlay if your provisioner requires it.

## Security Boundaries

| Layer | Mechanism | What It Contains |
| --- | --- | --- |
| VM kernel | `runtimeClassName: kata-qemu` | Separate guest Linux kernel per pod via KVM. |
| Pod | Restricted PSA, `uid 1000`, `readOnlyRootFilesystem: true`, `capabilities.drop: [ALL]`, `seccompProfile: RuntimeDefault`, `tini` PID 1 | No privilege escalation, immutable rootfs (only `/workspace`, `/tmp`, `/dev/shm` writable), automatic zombie reaping. |
| Cluster | `automountServiceAccountToken: false`, `enableServiceLinks: false`, `PriorityClass` `-100` (`Never`) | No k8s API token, no service env leaks, cannot preempt primary workloads. |
| Network | `CiliumNetworkPolicy` or `NetworkPolicy` | Zero inbound ingress; egress restricted to `kube-system:53` and public TCP `443`; explicit deny on `host`, `remote-node`, `kube-apiserver`, `169.254.0.0/16`, RFC1918, loopback, and `100.64.0.0/10`. |

**What is not protected:** Outbound public HTTPS (`443`) and DNS (`53`) are open so `nanocode` can reach model APIs and public docs. All jobs share one guest and `$NANOCODE_HOME`. Never place production secrets, private SSH keys, or private production data in `/workspace`.

Verify isolation after every deploy with `./scripts/nanocode-ctl verify-egress`.

## Optional: Remote Hand Mode

Because outbound TCP `443` is open with zero inbound ports exposed, this pod can dial out over `wss://` as an execution hand for a remote [durable-cloudflare](https://github.com/nanocodexyz/durable-cloudflare) or [durable-vercel](https://github.com/nanocodexyz/durable-vercel) brain:

```sh
NANOCODE_RUNNER_TOKEN="<shared-secret>" \
  nc hand "wss://<your-brain-host>/sessions/<session-id>/hands" \
  --name kvm-sandbox \
  -C /workspace/projects/<slug>
```
