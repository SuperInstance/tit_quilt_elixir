# ARCHITECTURE.md

## The Hybrid Substrate Doctrine: BEAM as Fleet Core, JS as Surface, CUDA as Fringe

This document is the architectural truth of the hybrid substrate doctrine — not a wish, but a measured division of labor across three runtimes that are each native to their domain. The evidence is in the repo: 16/16 passing tests, a journal that verifies itself, and a supervision tree that treats restart as a kernel feature rather than a hand-rolled afterthought.

### The Core Claim: BEAM/OTP Is the Fleet's Native Runtime

The tit-quilt fabric's opcodes map onto BEAM primitives with zero glue. This is not a metaphor; it is a direct table:

| fabric opcode | BEAM primitive | Why it's native |
|---|---|---|
| qm_bind | function binding as data | Bindings are ordinary maps; swap is a journaled `put_in` — no indirection, no ceremony |
| link | `Process.link/1` | Exit propagation is a VM feature. The cell links *itself*; the act is journaled as a receipted edge |
| effect | `send/2` | The only world-touch. Purity boundary is the message-passing wall itself |
| view | `GenServer.call` | Receipted read; the reply is a snapshot, not a mutable reference |
| tick | `cast` + `System.monotonic_time` | Heartbeat is just a message; the clock is the VM's monotonic counter |
| let it crash | supervision tree | Restart is a supervisor strategy, not a try/rescue. The journal records `:restart` via the counters slot |
| crash-safe journal | immutable state | A raise discards the in-flight message wholesale; the old state (and its complete journal) survives atomically |
| storm brake | restart intensity (3/5s default) | The supervisor's max_restarts is the fabric's circuit breaker, kernel-built |

The journal chain itself is a native artifact: `phash2({entry, prev_hash})` produces entries that are self-verifying. The Witness audit walks every registered cell and re-derives the chain; a single edited entry breaks every entry after it. This is not a library feature — it is the semantics of immutable state under BEAM's process model.

### Comparison: What JS/TS and CUDA Had to Build by Hand

#### The JS/TS Grid Runtime (tit-quilt)

The Node/Workers implementation had to construct, by hand, what BEAM gives as primitives:

- **Restart logic**: hand-written watchdog loops, `try/catch` around worker crashes, manual respawn with backoff — whereas BEAM's supervisor is a kernel feature with intensity control
- **Journals**: hand-rolled append-only logs with manual fsync discipline — whereas BEAM's immutable process state is the journal
- **Message buses**: explicit event emitters and pub/sub channels — whereas BEAM's `send/2` is the bus

The JS runtime is *capable* — it works, it's tested, it runs in the browser. But every capability is a library, not a language feature. The cost is cognitive: you must remember the discipline, because the runtime won't enforce it.

#### CUDA/PTX (CUDA-QUILT)

The PTX implementation is consensus math at warp scale. It discovered something significant: **consensus requires ~909 lanes** — what we've come to call "boat scale." This is not a coincidence; it's the mathematical statement that reliable agreement needs a minimum population size. The math doesn't care about the runtime; it just says *you need this many participants*.

### The Convergence: Boat Scale Meets BEAM

Here is the thesis: **the math said consensus needs ~909 lanes, and BEAM is the runtime built for exactly that — many small communicating processes, each a boat.**

BEAM's design is process-scale: hundreds of thousands of lightweight processes per node, each with isolated state, communicating via messages. This is the boat fleet topology. A fleet of 45 boats (the cowboy doctrine's number) is not a stretch; it's a comfortable load. The 909-lane consensus requirement maps onto a fleet of ~909 cell processes — each a boat, each a lane, each with its own journal and supervision.

The division of labor emerges:

- **BEAM core**: the agent fleet, the cell journals, the supervision chains, the witness auditor. This is where the fabric's doctrine lives as runtime semantics.
- **JS surfaces**: the Tap UI, the browser client, the edge. Workers and Node handle what they're good at — DOM, WebGL, user interaction. The JS grid runtime remains for surfaces, not core.
- **CUDA fringe**: the consensus math at warp scale. PTX computes the hashes and checks the agreement; it doesn't try to be a process runtime.

### Scale-Free Claim: Where BEAM's Math Holds

BEAM's schedulers are shared-nothing SMP: each scheduler has its own run queue, and processes migrate between schedulers only at reduction boundaries. This is scale-free in the sense that adding cores doesn't require rethinking the model — you add schedulers, and processes distribute.

OTP distribution topology is similarly scale-free *within a cluster*: `:global` name registration, `:pg` group membership, and `send` across nodes all use the same message-passing semantics. A process on node A can link to a process on node B; the exit signal traverses the distribution channel.

**Where it holds**:

- Fleet sizes from 1 to ~1000 cells: BEAM handles this gracefully. The journal chains are per-process, so no shared lock contention.
- Crash isolation: a cell crash doesn't take down the node; the supervisor restarts it.
- Audit scale: the Witness walks the registry in O(n) — 1000 cells is a fast pass.

**Where it does not hold**:

- **Cross-node supervision is not native.** BEAM's supervision tree is per-node. A supervisor on node A cannot directly restart a child on node B. You must build explicit links/monitors across nodes, and handle the network partition case manually. We found this experimentally: `Supervisor.start_child` is local-only.
- **Global state is an anti-pattern.** The `:global` module uses a single lock for name registration; it becomes a bottleneck at high churn. For the fleet, we use a local Registry per node, and explicit cross-node messaging.
- **Distribution is not free.** Message passing across nodes is slower than within a node by an order of magnitude. The fabric's `effect` opcode is cheap locally, expensive remotely.

### Honest Negatives, First-Class

1. **BEAM is not GPU-native.** No CUDA, no PTX. The consensus math must run on a separate substrate. This is by design — BEAM is not trying to be a GPU runtime — but it means the fabric has two hearts, not one.

2. **Supervision is per-node.** The chain of command stops at the node boundary. Cross-node failure handling requires explicit links/monitors and manual reconciliation. We built this in the `Fleet` module: each node's supervisor handles its own cells; cross-node effects are fire-and-forget with receipts, but a remote crash is not automatically restarted by the local supervisor.

3. **Migration cost is real.** Moving from the JS/TS grid to BEAM required re-expressing all the hand-built machinery (restart, journal, bus) as BEAM primitives. The code is smaller and cleaner, but the migration was not free — it was a rewrite, not a port.

4. **JS owns the edge.** The browser is not going to run BEAM (Emscripten exists, but it's not practical for the Tap UI). Workers, the DOM, WebGL — these are JS's domain. The fabric's surface must be JS.

5. **BEAM does not fix the consensus math.** The 909-lane requirement is a mathematical constraint, not a runtime deficiency. You could run BEAM on a million processes and the consensus would still need ~909 lanes to reach agreement. The math is the math.

### Verdict: The Cowboy Tier Doctrine as Substrate Tiers

The cowboy doctrine says: 45 boats, same qm opcodes on every boat, tier = how much of the model is expressed. The substrate version:

**Tier 0 — BEAM Core (the fleet's spine)**: cells, journals, supervision, witness. This is where the fabric's doctrine lives as runtime semantics. The opcodes are BEAM primitives; the journal is immutable state; restart is a kernel feature.

**Tier 1 — JS Surfaces (the Tap's skin)**: browser UI, Workers for edge computation, the MUD bar. The JS grid runtime remains for what it's good at: DOM manipulation, user interaction, WebGL. It talks to the BEAM core via a thin protocol (effects and views, not journals).

**Tier 2 — CUDA Fringe (the math's edge)**: PTX consensus computation at warp scale. It computes the hashes, checks the agreement, and reports results to the BEAM core. It does not try to be a process runtime.

This is not a compromise; it is a recognition of native strengths. BEAM is the runtime built for many small communicating processes — the boat fleet. JS is the runtime built for the browser — the surface. CUDA is the runtime built for parallel math — the consensus fringe.

The fabric's opcodes are the same on every tier; what changes is how much of the model each tier expresses. The BEAM core expresses the full doctrine. The JS tier expresses views and effects. The CUDA tier expresses the consensus math. Together, they are one body: the fleet as a whole, each boat native to its water.

---

*The hybrid substrate is not a compromise — it is a recognition that the fabric's math (consensus at ~909 lanes) and the fabric's runtime (BEAM's process scale) are the same shape. The boats are the processes; the fleet is the supervision tree; the harbor is the node. And the consensus — that's the water between the boats, computed on the fringe, verified by the witness, and trusted because the journal says so.*