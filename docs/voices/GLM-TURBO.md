# GLM-TURBO — the fast read (2026-08-28)

- **The zap-to-absent-cell seam is the only real bug, and it's still open.** Registry resolution during a restart window kills the *sender* — BEAM raw send to a dead pid is a no-op, but the fabric turned it into a cascade. The experiment patches around it with crash pacing; the fix (journal a `:miss`, don't raise) is obvious but unwritten. Do that tonight.

- **Restarted cells come back empty.** Crash erases journal and bindings, starts a fresh chain at `:restart`. The audit counts 10 restarts but can't see what those cells *knew before* — 11,582 entries are clean because the dead cells' history simply vanished. The supervisor is the only witness to the gap. If doctrine means anything, a restarted cell should inherit its predecessor's journal (or at least its last hash) so the chain doesn't silently bifurcate.

- **120k msgs/sec with full receipting is the headline number.** 8.2 µs per world-touch including journal appends, phash2 chaining, and registry lookup. This is fast enough that the cost argument (''auditing is free enough to always leave on'') actually holds. The JS prototype can't touch this without a hand-built message bus.

- **Hot swap works exactly as claimed.** Same pid, unbroken sequence, journaled code identity. This is the strongest `qm_bind` proof in the fleet — a map update with a receipt is live agent evolution. No other prototype does this without downtime.

- **What's missing: zero distributed results in the main table.** exp6 exists (distributed), has its own RESULTS file, but the summary table stops at exp5. If distributed crashes, hot swaps, and effect routing work across nodes, that's the whole cowboy doctrine at the OTP level — read that file and fold it in. If it doesn't work yet, that's tonight's work.
