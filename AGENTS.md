# Development

This repository packages a hardened single-operator [nanocode](https://nanocode.xyz) sandbox for bare-metal Kubernetes hosts running Kata Containers (`kata-qemu`). It complements [durable-cloudflare](https://github.com/nanocodexyz/durable-cloudflare) and [durable-vercel](https://github.com/nanocodexyz/durable-vercel) by covering the bare-metal native-CLI host: full Linux filesystem, `tmux`, optional browser/database toolchains, VM kernel isolation, and `443`-only public egress.

## Rules

- Keep manifests, scripts, templates, and skills strictly agnostic: never hardcode models, harnesses, providers, CoreDNS pod labels, StorageClass names, hostnames, or personal paths.
- Keep `k8s/base/` minimal and clean. Site-specific choices belong in Kustomize overlays (`k8s/overlays/local/`, gitignored).
- Never bypass SSH host-key checks (`StrictHostKeyChecking=yes`) or mount Kubernetes service-account tokens into the sandbox pod.
- Never place credentials, `.env` files, or private artifacts under version control.
- Validate changes before pushing:
  - `bash -n scripts/nanocode-ctl scripts/nanocode-task templates/loop-driver.sh`
  - `shellcheck scripts/nanocode-ctl scripts/nanocode-task templates/loop-driver.sh`
  - `kubectl kustomize` on `k8s/base`, `k8s/overlays/cilium`, `k8s/overlays/standard-netpol`, and `k8s/overlays/example-custom`
- This file holds stable principles. `DECISIONS.md` logs concrete architectural choices and what each change established.
