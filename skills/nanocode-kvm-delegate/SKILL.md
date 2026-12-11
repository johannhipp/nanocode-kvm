---
name: nanocode-kvm-delegate
description: Delegate long-running, multi-pass research or isolated engineering tasks to your hardened Kubernetes + Kata QEMU nanocode sandbox. Keeps running after disconnect in tmux, resumes by durable session ID, and retrieves verified Markdown reports. Never send production credentials or private production data.
---

# Nanocode KVM Delegation

Delegate bounded, multi-pass public-source research or isolated engineering tasks to a running `nanocode-kvm` sandbox. This skill is completely model-, provider-, and host-agnostic—it reads connection details from `~/.config/nanocode-kvm/config.env`.

## 1. Load Config & Check Guest Status

1. Read `~/.config/nanocode-kvm/config.env` (or check `$NANOCODE_KVM_CONFIG`). If it does not exist, stop and tell the user to run the `nanocode-kvm` setup skill first.
2. Check guest readiness, active tmux sessions, and free disk space:
   ```bash
   nanocode-ctl status
   ```
   - Never bypass SSH host-key checks (`StrictHostKeyChecking=yes`).
   - Do not run jobs on the Kubernetes host shell; always run inside the sandbox pod.
   - Check `/workspace` free space before cloning repositories or downloading datasets.
   - If parked (`replicas=0`), wake it with `nanocode-ctl wake` only with user intent, and never park the guest while another tmux job is running.

## 2. Scope & Isolate Each Job

1. Give every job a unique slug directory under `/workspace/projects/<slug>` with `umask 077` and its own named `tmux` session:
   ```bash
   job="<slug>"
   umask 077
   mkdir -p "/workspace/projects/${job}"
   tmux new-session -d -s "${job}" -c "/workspace/projects/${job}"
   ```
2. Write a bounded `BRIEF.md` inside `/workspace/projects/${job}` (see `templates/BRIEF.md`): exact goal or metric target, scope, verification commands, deadline, stop condition, and required `NOTES.md` + `REPORT.md`.
3. **Never copy production credentials, `.env` secrets, private keys, or sensitive production data into `/workspace`.** For repo work, use a clean checkout inside `/workspace/projects/<slug>`.

## 3. Launch, Steer, or Loop Across Passes

* **Interactive steering:** Attach to the job's `tmux` session and run `nc` (uses the guest's `nc default`, or pass any `-m`, `--harness`, `-t`, `--gateway` flags explicitly).
* **Logged headless pass:** Run `nanocode-task` inside the job directory and `tmux` session:
  ```bash
  nanocode-task 'Read BRIEF.md. Complete pass 1 and checkpoint findings and next steps to NOTES.md.'
  ```
  `nanocode-task` enforces single concurrency (`flock`), caps each pass at 90 minutes by default (`--time-limit 5400`, override with `NANOCODE_TASK_MAX_MINUTES`), and writes `reply.md` and `trace.log` under `/workspace/runs/`.
* **Multi-hour (>90m) runs:** Copy `templates/loop-driver.sh` into `/workspace/projects/<slug>` or loop `nanocode-task --resume <session-id>` inside `tmux`, extracting the session ID from `grep -m1 '^session ' trace.log` or `nc sessions`. Continue the same durable session ID across passes rather than starting from scratch.

## 4. Retrieve & Verify Artifacts

1. Pull `REPORT.md` to the local `NANOCODE_OUTPUT_DIR` (from `config.env`):
   ```bash
   nanocode-ctl pull "/workspace/projects/${job}/REPORT.md" "${NANOCODE_OUTPUT_DIR}/${job}.md"
   ```
2. Verify the retrieved report is non-empty, cites primary sources/commits/measurements, and actually answers `BRIEF.md` before declaring the task complete.
3. When handing back status to the user, report: job slug, session ID (if known), whether the `tmux` session is still running or finished, and the local path to the retrieved report. A launched job is not a finished report.
