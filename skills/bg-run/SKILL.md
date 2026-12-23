---
name: bg-run
description: Use bg-run before launching CPU-heavy builds, test suites, bulk linting or indexing that can yield to interactive work, or when the user requests low-priority execution.
---

# Run batch work at lower priority

1. Choose the narrowest command the task requires. Keep quick checks, interactive tools, dev servers and timing benchmarks at normal priority.
2. Check `command -v bg-run` on the host doing the work. If unavailable, run normally unless the user required low priority. In that case, stop and report the missing command.
3. Prefix the executable and its arguments directly, for example `bg-run cargo test --workspace` or `bg-run npm run build`. Wrap the job, not the agent or terminal. Child processes inherit the scope; existing daemons do not. Akan already schedules Nix daemon builds separately.
4. Wait for the result. `bg-run` lowers CPU priority under contention; it does not detach the job. Preserve the exit status and output. Never retry a failed command at normal priority just because it ran under `bg-run`.
