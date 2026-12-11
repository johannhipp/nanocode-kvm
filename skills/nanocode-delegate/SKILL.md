---
name: nanocode-delegate
description: Delegate long-running, multi-pass research or isolated engineering tasks to a running nanocode-kvm sandbox on your bare-metal Kubernetes host. Keeps running after disconnect in tmux, resumes by durable session ID, and retrieves verified Markdown reports. Never send production credentials or private production data.
---

# nanocode-delegate

Runs bounded, multi-pass research or isolated engineering tasks inside a Kata QEMU `nanocode` guest configured by `nanocode-kvm`. Model, harness, provider, and host agnostic—connection details come from `~/.config/nanocode-kvm/config.env`.

To install this skill, add `johannhipp/skills` via `npx skills add johannhipp/skills`, or copy this file to `.agents/skills/nanocode-delegate/SKILL.md`, `.claude/skills/nanocode-delegate/SKILL.md`, or `~/.codex/skills/nanocode-delegate/SKILL.md`.

## Check config and guest state

Read `~/.config/nanocode-kvm/config.env` (or `$NANOCODE_KVM_CONFIG`). If it does not exist, stop and tell the user to run the `nanocode-kvm` setup skill first.

Locate `nanocode-ctl` on `$PATH` (or at `${NANOCODE_KVM_REPO:-$HOME/.local/share/nanocode-kvm}/scripts/nanocode-ctl`). Check readiness, active `tmux` sessions, and free disk space before launching anything:

```sh
nanocode-ctl status
```

If the guest is parked (`replicas=0`), wake it with `nanocode-ctl wake`. Check `/workspace` free space before cloning repositories or downloading datasets.

## Launch a job

Give every job its own slug directory under `/workspace/projects/<slug>` with `umask 077` and its own named `tmux` session inside the sandbox pod:

```sh
job="<slug>"
umask 077
mkdir -p "/workspace/projects/${job}"
tmux new-session -d -s "${job}" -c "/workspace/projects/${job}"
```

Write a bounded `BRIEF.md` inside `/workspace/projects/${job}` (following `templates/BRIEF.md` in `$NANOCODE_KVM_REPO`): exact goal or metric target, scope, verification commands, wall-clock deadline, stop condition, and required `NOTES.md` and `REPORT.md`. For code work, use an isolated checkout inside `/workspace/projects/${job}` with zero production credentials.

- **Live steering:** Attach to the job's `tmux` session and run `nc` (uses saved `nc default`, or pass any `-m`, `--harness`, `-t`, `--gateway` flags).
- **Single logged pass:** Run `nanocode-task` inside `/workspace/projects/${job}` in the job's `tmux` session. It enforces one active pass at a time (`flock`), caps each pass at 90 minutes (`--time-limit 5400`, override with `NANOCODE_TASK_MAX_MINUTES`), and writes `reply.md` and `trace.log` under `/workspace/runs/`:
  ```sh
  nanocode-task 'Read BRIEF.md. Complete pass 1 and checkpoint findings and next steps to NOTES.md.'
  ```
- **Multi-hour runs (>90m):** Copy `templates/loop-driver.sh` from `$NANOCODE_KVM_REPO` or loop `nanocode-task --resume <session-id>` inside `tmux`, extracting the session ID printed on stderr (`grep -m1 '^session ' trace.log`) or from `nc sessions`. Continue the same durable session ID across passes instead of starting over.

## Retrieve and verify results

Pull the finished report to `NANOCODE_OUTPUT_DIR` from `config.env`:

```sh
nanocode-ctl pull "/workspace/projects/${job}/REPORT.md" "${NANOCODE_OUTPUT_DIR}/${job}.md"
```

Verify the local file is non-empty, cites primary sources/commits/measurements, and answers `BRIEF.md` before declaring the job complete. When handing status back to the user, state the job slug, session ID (if known), whether the `tmux` session is still running or finished, and the local path if retrieved.

## Rules

- Never bypass SSH host-key checks (`StrictHostKeyChecking=yes`) and never run jobs on the Kubernetes host shell.
- Never place production credentials, `.env` secrets, private keys, or private production data in `/workspace`.
- Never park the guest while a `tmux` job is still running.
- A launched job is not a finished report.
