# EXP-6 — DISTRIBUTED: the fleet across BEAM nodes

Run: 2026-08-28, one laptop (WSL2), two BEAM OS processes on 127.0.0.1.
Script: `experiments/exp6_distributed.exs` (run with `mix run`, output sections [0]–[9]).

Setup: node `a@127.0.0.1` (the `mix run` VM), node `b@127.0.0.1` (a second
BEAM spawned by the script via `elixir --name b@127.0.0.1 -S mix run --no-halt`).
Each node runs the full app: its own Registry, its own Witness, its own
supervision trees. A cell on each node, cross-node effects between them.

The plan said to `Node.start` both node names in one VM. That is impossible —
one VM hosts exactly one node; the second call returns
`{:error, {:already_started, pid}}`. The one-machine distributed test is two
VMs. That is what ran.

## Numbers

| measurement | value |
|---|---|
| cross-node effects (a's cell → b's cell), tick-driven | **1000/1000 delivered** |
| wall time for the 1000 | 0.107 s |
| cross-node effect throughput (journaled both ends) | **~9,300 effects/sec** |
| single `rpc.call` round-trip (a→b→a) | 951 µs cold / ~370 µs batched avg |
| effect receipt on b | `:received` entry, sender pid foreign (`<9750.x.x>`), hash-chained |
| journal integrity after all runs | `clean?: true` on both Witnesses |

Each of the 1000 effects costs one journal stamp on the sender (tick +
effect receipt) and one `:received` entry on the receiver — the throughput
number includes full journaling at both ends, not bare wire sends.

## Failure drills (all observed, not inferred)

1. **Crash b's cell** (rpc `Cell.crash`): pid `<20522.156.0>` → `<20522.1167.0>`,
   restarted by b's own supervisor. b's `Witness.audit`: `clean? true`,
   `restarts 1` (the restart marker is a journaled receipt, seq 1). Node a's
   cell pid unchanged; a's audit `clean? true, restarts 0`.
2. **Crash a's cell** (negative check): a's supervisor restarted it
   (`<0.161.0>` → `<0.162.0>`). b's cell pid **unchanged**; b's restart
   count before/after: 1/1. b never noticed.
3. **Kill node b entirely** (`init.stop`): a keeps running, audit clean.
   b's cells died with b. No migration, no failover.

## What BEAM distribution gives the fabric for free

- **Pids are first-class network addresses.** `send(pid, msg)` crosses the
  node boundary transparently — no serialization, no wire format, no
  addressing scheme. The local cell's effect receipts (journal entries)
  contain the remote pid as-is.
- **Symmetric mesh.** `Node.connect` once; both nodes see each other.
- **Per-node isolation.** Registries, Witnesses, and supervisors are local
  by default — a's crashes are invisible to b (drill 2 proves it).
- **Remote code invocation.** `:rpc.call` runs any module on any node
  without deployment steps.
- **Delivery receipts for free.** 1000 fire-and-forget cross-node effects,
  1000 journaled arrivals, hash chain unbroken.

## What it does NOT give (each one paid for in this experiment)

1. **Two nodes in one VM.** `Node.start` a second time: `{:error,
   {:already_started, pid}}`. One VM = one node, always.
2. **Connection ≠ readiness.** `Node.connect` succeeds the moment the
   remote VM boots — seconds *before* `mix run` has loaded the app. An
   immediate `ensure_all_started` rpc hit a half-booted node and failed.
   You must await the app (poll `which_applications`).
3. **rpc-started supervision trees die at rpc return.** A supervisor is
   linked to its caller; the rpc caller is transient. The chain on b was
   gone the instant the rpc returned (`whereis` → nil). Cure: a persistent
   owner on the target node — `TitQuiltElixir.Tender.own_chain/2` (new,
   `lib/tit_quilt_elixir/tender.ex`), spawned with `Node.spawn(node,
   Tender, :own_chain, ...)`.
4. **Script closures do not travel.** `Node.spawn(b, fn -> ... end)` with a
   fun defined in the experiment script fails on b: the defining module
   doesn't exist there. Only code loaded on both nodes can run on both
   nodes. (Same rule as hot-swap bindings: the code has to be there.)
5. **Supervision is per-node — cross-node supervision is NOT automatic.**
   The core negative check: crashing a's cell restarts a's cell only.
   Nothing on b restarts, nothing on b notices. `Process.link` propagates
   exits across nodes, but *nothing restarts across nodes*. Cross-node
   liveness must be built explicitly: monitors (`Node.monitor`) to *see*
   the death, plus a decision to remotely restart — the fleet's job, not
   OTP's.
6. **No failover.** When node b stopped, its names and cells simply ceased
   to exist. OTP ships no migration of processes or state. (Relevant to
   the boat doctrine: each boat must own its own restart policy, and the
   fleet layer above must own the "boat is gone" policy.)

## A bug the journals caught mid-experiment

The first full run showed 2000 receipts on b for 1000 effects. The cause
was not distribution: a parallel change to `cell.ex` (effect-results
capture) fired each tick's effect twice — once inside the journal payload
builder, once in the trailing send loop. The receivers' hash-chained
journals caught the duplicate immediately; the fix (send once, during the
result capture) is in `cell.ex`, and all 17 tests pass. Worth noting: the
distributed test caught a bug that single-node tests hadn't — two nodes'
journals disagreeing is a strong signal.

## Toolchain footnotes (WSL2, rootless relocatable OTP)

- BEAM rewrites its own `PATH` at startup, putting the *unpatched*
  erts-bin `erl` first; a child `System.cmd("sh", ...)` then resolves
  `erl` to a copy with a Debian-hardcoded `ROOTDIR`. Fix: pin
  `PATH=~/.local/opt/beams/usr/bin:$PATH` on spawned nodes.
- `pkill -f` self-match: a pattern that appears verbatim anywhere in the
  same command line kills your own session. Bracket-class the pattern
  (`'[n]ame b@127.0.0.1'`) and keep the literal out of the command.

## Files

- `experiments/exp6_distributed.exs` — the experiment (sections [0]–[9])
- `lib/tit_quilt_elixir/tender.ex` — persistent remote chain owner (new)
- `lib/tit_quilt_elixir/cell.ex` — double-send fix in `run/3`
