# Bare-Metal Host Setup (Kubernetes + Kata QEMU + Network Policy)

This guide covers the host-side prerequisites for running `nanocode-kvm` on a Linux bare-metal server or KVM-capable VM where you have full root access.

## 1. Verify Hardware Virtualization (`/dev/kvm`)

Kata Containers launches each sandbox pod inside its own lightweight QEMU virtual machine. Confirm KVM is available on the host:

```bash
ls -la /dev/kvm
grep -E -c '(vmx|svm)' /proc/cpuinfo
```

If `/dev/kvm` is missing or the count is `0`, enable virtualization in BIOS/UEFI or verify your provider exposes nested virtualization.

## 2. Install Kubernetes (Single-Node Example with k3s)

Any Kubernetes distribution that supports `RuntimeClass` and `NetworkPolicy` (or Cilium) works. A minimal bare-metal setup with **k3s** (disabling the built-in Flannel CNI if you plan to install Cilium):

```bash
curl -sfL https://get.k3s.io | INSTALL_K3S_EXEC="server --flannel-backend=none --disable-network-policy" sh -
```

If you prefer k3s's default CNI + kube-router NetworkPolicy instead of Cilium, install k3s normally and use the `k8s/overlays/standard-netpol` overlay.

## 3. Install a Policy-Enforcing CNI

### Option A: Cilium (Recommended)
Cilium enforces identity-aware `CiliumNetworkPolicy` rules including `egressDeny` on `host`, `remote-node`, `kube-apiserver`, and private CIDRs:

```bash
cilium install
cilium status --wait
```

Use the `k8s/overlays/cilium` overlay (also included by `k8s/overlays/example-custom`).

### Option B: Standard Kubernetes `NetworkPolicy`
Any CNI that enforces egress `NetworkPolicy` (Calico, Antrea, kube-router, etc.) works with `k8s/overlays/standard-netpol`. Verify your CNI actually enforces **egress** rules—some minimal CNIs ignore `NetworkPolicy` silently. Always run `./scripts/nanocode-ctl verify-egress` after deploying.

## 4. Install Kata Containers (`kata-qemu` RuntimeClass)

Install Kata Containers and register the `kata-qemu` handler with containerd (for k3s, via `/var/lib/rancher/k3s/agent/etc/containerd/config.toml.tmpl` or the official `kata-deploy` DaemonSet):

```bash
kubectl apply -f https://raw.githubusercontent.com/kata-containers/kata-containers/main/tools/packaging/kata-deploy/kata-rbac/base/kata-rbac.yaml
kubectl apply -f https://raw.githubusercontent.com/kata-containers/kata-containers/main/tools/packaging/kata-deploy/kata-deploy/base/kata-deploy.yaml
kubectl apply -f https://raw.githubusercontent.com/kata-containers/kata-containers/main/tools/packaging/kata-deploy/runtimeclasses/kata-runtimeClasses.yaml
```

Verify the `kata-qemu` RuntimeClass is registered:

```bash
kubectl get runtimeclass kata-qemu
```

## 5. Verify a Default StorageClass

The base PVC requests `32Gi` with `accessModes: [ReadWriteOncePod]` and omits `storageClassName` so your cluster's default provisioner is used:

```bash
kubectl get storageclass
```

If your StorageClass does not support `ReadWriteOncePod` (for example, some hostpath provisioners), override `accessModes` to `[ReadWriteOnce]` and optionally pin `storageClassName` in your overlay's `patches/pvc-patch.yaml`.

## 6. DNS Independence

Neither network policy overlay assumes CoreDNS labels. Both allow TCP/UDP port `53` to the `kube-system` namespace so CoreDNS, kube-dns, NodeLocal DNSCache, or Unbound work without label coupling. If your cluster runs DNS in a different namespace, update that single namespace label in your overlay.
