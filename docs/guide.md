# Host Setup & Security Guide

Reference for the bare-metal prerequisites, isolation guarantees, and optional Remote Hand mode used by `nanocode-kvm`.

## Host Prerequisites

1. **KVM virtualization (`/dev/kvm`):** Kata Containers runs each pod inside a QEMU microVM. Confirm `/dev/kvm` exists and CPU virtualization (`vmx` or `svm`) is enabled on the host.
2. **Kubernetes:** Any distribution supporting `RuntimeClass` and egress network policies works. For a single-node bare-metal k3s install with Cilium:
   ```sh
   curl -sfL https://get.k3s.io | INSTALL_K3S_EXEC="server --flannel-backend=none --disable-network-policy" sh -
   ```
3. **Policy-enforcing CNI:**
   - **Cilium (recommended):** On a single-node host, set `operator.replicas=1` so the second operator replica does not stay `Pending` (and pass `KUBECONFIG=/etc/rancher/k3s/k3s.yaml` on k3s):
     ```sh
     KUBECONFIG=/etc/rancher/k3s/k3s.yaml cilium install --set operator.replicas=1
     KUBECONFIG=/etc/rancher/k3s/k3s.yaml cilium status --wait
     ```
     Pair with `k8s/overlays/cilium`.
   - **Standard `NetworkPolicy`:** Calico, Antrea, kube-router, etc., paired with `k8s/overlays/standard-netpol`. Verify your CNI enforces egress rules.
   - **DNS-agnostic:** Both overlays allow TCP/UDP port `53` to the `kube-system` namespace rather than hardcoding CoreDNS pod labels. Change that namespace label only if your cluster hosts DNS elsewhere.
4. **Kata Containers (`kata-qemu`):** On k3s, containerd lives under `/var/lib/rancher/k3s/agent/etc/containerd/` rather than `/etc/containerd/`, so pass `k8sDistribution=k3s` when installing via Kata's Helm chart (omit or use `k8s` on standard Kubernetes):
   ```sh
   helm install kata-deploy oci://ghcr.io/kata-containers/kata-deploy-charts/kata-deploy \
     --namespace kube-system \
     --set k8sDistribution=k3s
   kubectl get runtimeclass kata-qemu
   ```
5. **StorageClass:** `k8s/base/pvc.yaml` requests `32Gi` with `ReadWriteOncePod` and uses your cluster's default `StorageClass`. Override `storageClassName` or switch `accessModes` to `ReadWriteOnce` in your overlay if your provisioner requires it.
6. **Container image:** Build and import on the Linux host itself (`make build BUILDER=docker|podman|nerdctl` + `make import`), or point your overlay at a prebuilt image in a container registry so the host needs no builder at all.

## Security Boundaries

| Layer | Mechanism | What It Contains |
| --- | --- | --- |
| VM kernel | `runtimeClassName: kata-qemu` | Separate guest Linux kernel per pod via KVM. |
| Pod | Restricted PSA, `uid 1000`, `readOnlyRootFilesystem: true`, `capabilities.drop: [ALL]`, `seccompProfile: RuntimeDefault`, `tini` PID 1 | No privilege escalation, immutable rootfs (only `/workspace`, `/tmp`, `/dev/shm` writable), automatic zombie reaping. |
| Cluster | `automountServiceAccountToken: false`, `enableServiceLinks: false`, `PriorityClass` `-100` (`Never`) | No k8s API token, no service env leaks, cannot preempt primary workloads. |
| Network | `CiliumNetworkPolicy` or `NetworkPolicy` | Zero inbound ingress; egress restricted to `kube-system:53` and public TCP `443`; explicit deny on `host`, `remote-node`, `kube-apiserver`, `169.254.0.0/16`, RFC1918, loopback, and `100.64.0.0/10`. |

**What is not protected:** Outbound public HTTPS (`443`) and DNS (`53`) are open so `nanocode` can reach model APIs and public docs. All jobs share one guest and `$NANOCODE_HOME`. Never place production secrets, private SSH keys, or private production data in `/workspace`.

Verify isolation after every deploy with `nanocode-ctl verify-egress`.

## Optional: Remote Hand Mode

Because outbound TCP `443` is open with zero inbound ports exposed, this pod can dial out over `wss://` as an execution hand for a remote [durable-cloudflare](https://github.com/nanocodexyz/durable-cloudflare) or [durable-vercel](https://github.com/nanocodexyz/durable-vercel) brain:

```sh
NANOCODE_RUNNER_TOKEN="<shared-secret>" \
  nc hand "wss://<your-brain-host>/sessions/<session-id>/hands" \
  --name kvm-sandbox \
  -C /workspace/projects/<slug>
```
