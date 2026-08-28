# tit-quilt-elixir

The universal compute fabric (tit-quilt) encoded in Elixir/BEAM.

**Verified (2026-08-28):** 16/16 tests pass, `mix compile --warnings-as-errors` clean.

The claim under test: an elixir encoding gives *innate* agentic alignment —
the fabric's opcodes are BEAM primitives with different names, so the
doctrine (let it crash, crash-safe journals, witnesses, hot reload, the
chain of command) is the semantics of the runtime, not code bolted onto it.

```
fabric           BEAM
-----            ----
qm_bind          function binding as data (swapable live, receipted)
link             Process.link/1 (exit propagation; the act is the cell's own)
effect           send/2 (the only world-touch; purity boundary)
view             GenServer.call (receipted read)
tick             cast + monotonic_time (heartbeat)
let it crash     supervision tree (restart is a kernel feature)
crash-safe journal  immutable state (a raise can never tear an entry)
witnesses        hash-chained journal + self-auditing Witness
storm brake      supervisor restart intensity (3/5s default)
```

## Build

```
source ~/.config/fleet/beams.env   # rootless OTP 27 / Elixir 1.18.3
mix deps.get && mix test
```

## Layout

- `lib/tit_quilt_elixir/` — Cell (the opcodes), Fleet (supervision shapes),
  Witness (the auditor)
- `experiments/` — spawn storms, throughput, crash cascades, hot swaps,
  chaos audits, distributed nodes — numbers in `RESULTS.md` /
  `RESULTS-DISTRIBUTED.md`
- `docs/` — the trail: `FELT-EXPERIENCE.md` (what building it felt like),
  `ARCHITECTURE.md` (the hybrid substrate doctrine), `ALCHEMY.md` (the
  framing)

## Findings worth reading

- [FELT-EXPERIENCE.md](docs/FELT-EXPERIENCE.md) — the crash that the
  supervisor just… handled. The journal that cannot tear.
- [ARCHITECTURE.md](docs/ARCHITECTURE.md) — BEAM core / JS surface / CUDA
  fringe; the 909-lane boat-scale convergence.
- [RESULTS-DISTRIBUTED.md](experiments/RESULTS-DISTRIBUTED.md) — what OTP
  distribution gives free, and the per-node supervision limit it does not.
- [CONTEXT.md](CONTEXT.md) — the question, the mapping, the OTP 27 gotchas
  already paid (counters 1-indexed, per-module fun identities, no
  `Process.link/2`).
