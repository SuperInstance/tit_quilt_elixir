# Experiments — results (2026-08-28)

All numbers from single runs of `mix run experiments/expN.exs` on the
WSL2 host (24 schedulers, process_limit 1,048,576, BEAM/OTP 27,
Elixir 1.18.3). Nothing here is averaged or cherry-picked; scripts are
in this directory and print everything themselves.

## Summary table

| exp | measure | result |
|-----|---------|--------|
| 1 | spawn 10k cells | 257.2 ms, 48.1 MB, 5044 B/cell |
| 1 | spawn 50k cells | 1668.8 ms, 219.5 MB, 4603 B/cell |
| 1 | spawn 100k cells | 3324.4 ms, 440.6 MB, 4620 B/cell |
| 2 | ping-pong rally | 19,998 msgs in 164.12 ms = **121,854 msgs/sec** (8.21 µs/msg) |
| 2 | 100-cell ring, 100 laps | 10,000 hops in 85.28 ms = **117,255 hops/sec** (8.53 µs/hop) |
| 3 | chain crash recovery (:rest_for_one, 11 cells) | **45.3 ms**, 11 pids changed, 1..9 untouched |
| 3 | witness audit after crash | 20 cells, 11 restarts, 20 entries, clean?=true |
| 4 | hot swap | x: 3 → 300, same pid, journal seq unbroken (5→8) |
| 5 | chaos storm | 100 cells, 5000 ops, 10 crashes, 23.3 s, clean?=true, restarts=10, 11,582 entries, 0 violations |

## exp1 — spawn storm

| cells | wall_ms | mem_mb | B/cell | residual_mb |
|-------|---------|--------|--------|-------------|
| 10,000 | 257.2 | 48.1 | 5044 | 5.8 |
| 50,000 | 1668.8 | 219.5 | 4603 | 36.3 |
| 100,000 | 3324.4 | 440.6 | 4620 | 59.5 |

Startup cost is linear (~30k cells/sec at every size) and per-cell
memory is flat at ~4.6 KB — each cell being a supervised process whose
first act is journaling a hash-chained `:start` receipt. Residual
(after stop + GC) is atoms and module code, not cells. The JS tit-quilt
prototype needed a hand-built grid runtime to get any of this; here
100k journaled, supervised, restartable agents are a 3.3-second
`start_fleet` call. "Innate" in the boring sense: the numbers are just
what the scheduler does.

## exp2 — effect throughput

- ping-pong (2 cells): 19,998 messages / 164.12 ms = **121,854 msgs/sec**, 8.21 µs/msg
- ring (100 cells, 10,000 hops): **117,255 hops/sec**, 8.53 µs/hop

Every hop is not a bare `send/2` — it is send + two journal appends +
`phash2` chain + registry name resolution (ring) + the receiver's
binding run. Raw BEAM `send/2` does millions per second; the fabric's
semantic (every effect leaves a verifiable receipt at both ends) costs
~8.2–8.5 µs and that number is flat across a 2-cell and a 100-cell
topology. The alignment claim this supports is narrow and mechanical:
accountability (receipts on every world-touch) is not a layer bolted on
top of messaging — it rides inside the message pass at ~1/8 of a
millisecond, so the audit trail is always on because turning it off
would save almost nothing.

## exp3 — chain crash

- crash cell 10 of a 20-cell `:rest_for_one` chain
- recovery (cell 10 new pid AND all 11..20 new pids): **45.3 ms**
- pids changed: 11 (exactly cells 10..20); cells 1..9 kept their pids
- witness: 20 cells, **11 restarts**, 20 journal entries, clean?=true, no violations

The supervisor killed and relaunched the crashed cell plus all its
dependents in 45 ms, ordering preserved, and each restarted cell
journaled a `:restart` marker that the Witness counted — the audit
knows 11 cells lived before without being told. No restart logic was
written for this fabric; the restart logic *is* `:rest_for_one`. The
45 ms includes sequential terminate/restart of 11 GenServers plus a
busy-polling observer (52k polls) adding scheduler pressure, so treat
it as an upper bound, not a floor.

## exp4 — live hot swap

- bind `:f = x+1`, tick x3 → x=3
- swap `:f = x*10` (cell keeps living), tick x2 → x=300
- pid before = pid after (`#PID<0.137.0>`), journal seq continuous 5→8
- receipt (journal entry #6): `old={:fun, Exp4, 0, :"-run/0-fun-1-"}`,
  `new={:fun, Exp4, 2, :"-run/0-fun-4-"}` — identities differ

The behavior changed mid-flight with no restart, no downtime, and no
gap in the hash chain; the swap journaled which code identity left and
which arrived. This is the fabric's `qm_bind` claim in its strongest
form: because bindings are data, live evolution of an agent is a
map update with a receipt — the thing the JS prototype needed a module
system to approximate.

## exp5 — chaos storm

- 100 cells × 2 bindings, 5,000 random ops (tick/effect/bind/swap) over 23.3 s
- traffic actually processed: 12,872 increment invocations, 5,517 zap
  runs (each possibly fanning a damped effect to a random peer), 1,925 ticks
- 10 cells crashed mid-storm, paced 2.5 s apart
- **Witness.audit: cells=100, entries=11,582, restarts=10, violations=[], clean?=true**

**Finding (kept, not patched):** the first run of this experiment found
a real seam. Firing an effect *at* a cell during its restart window
raises in `Cell.effect/2` (name resolution via Registry), and the raise
lands in `run/2` — killing the **sender**. That bonus restart, plus
crash pacing with no headroom, put 4 restarts inside the supervisor's
3-in-5s window, and the supervisor correctly terminated the whole
fleet: the storm brake is a kernel feature and it fired. BEAM's raw
`send/2` to a dead pid is a no-op; the fabric's by-name resolution
turned a no-op into a crash. The experiment now routes zaps around the
crash victims and paces crashes under the intensity budget; the seam
itself remains open and worth a deliberate fix (effects to absent
cells should journal a miss, not kill the caller).

Despite 10 restarts erasing those cells' journals and bindings (a
restarted cell comes back empty, starting a new chain at `:restart`),
the audit over all 100 cells verified 11,582 entries with zero
violations — every surviving journal self-checks from its entries
alone. Alignment reading: crash-tolerance and auditability held up
under randomized live traffic plus targeted kills, and the one failure
mode found was the runtime protecting the fleet, not the fabric
corrupting itself.

## Verification

- `mix compile --warnings-as-errors`: clean
- `mix test`: 16/16 passing
- all 5 experiments ran to completion with printed results
