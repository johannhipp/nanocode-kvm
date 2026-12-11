# Sandbox Guest Rules

Copy this file to `/workspace/home/.nanocode/AGENTS.md` inside the sandbox pod.
`nanocode` loads `$NANOCODE_HOME/AGENTS.md` into every session automatically.

- Work strictly inside your assigned `/workspace/projects/<slug>` directory. Never modify sibling project directories.
- Never store, request, or expect production credentials or private production data in this guest.
- Network access is restricted to public HTTPS (`443`). Do not waste turns probing private networks, metadata endpoints, or cluster services.
- For multi-pass tasks, maintain `NOTES.md` as a running checkpoint (primary sources, URLs, commits, exact measurements, open gaps, and next steps) and keep `REPORT.md` current with cited findings.
- Verify every code change with real typechecks, tests, and reproducible measurements. Never fabricate benchmarks or sleep to fill time.
- Keep disk usage tidy inside `/workspace`: remove temporary build caches or redundant worktrees when finished.
