# Optional: Using This Sandbox as a Remote Hand

Nanocode supports separating the **brain** (e.g., a durable `nanocode-ts` deployment on Cloudflare Workers or Vercel Functions) from the **hands** (an execution machine with a real filesystem, compilers, browsers, or databases).

Because this sandbox allows outbound TCP `443` and blocks all inbound traffic, it naturally works as a **dial-out Remote Hand** over `wss://` without opening any ingress ports on your cluster:

```bash
# Inside the sandbox pod (in a tmux session under /workspace/projects/<slug>):
NANOCODE_RUNNER_TOKEN="<shared-secret>" \
  nc hand "wss://<your-worker-or-vercel-host>/sessions/<session-id>/hands" \
  --name kvm-sandbox \
  -C /workspace/projects/<slug>
```

Keep the same security boundary in mind: the remote brain can execute arbitrary shell commands and Code Mode scripts inside the guest, bounded by the Kata microVM, read-only rootfs, and Cilium `443`-only egress policy.
