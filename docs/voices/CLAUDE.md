# CLAUDE: The Elixir Shift — Architecture Realignment

**TIT-QUILT-ELIXIR vs. the JavaScript/TypeScript Stack: What Changes, What Stays**

The original tit-quilt on Node.js was a runtime built *against* the grain — every supervisor, journal, link, effect, restart behavior had to be hand-encoded in user space. OTP/BEAM inverts this: the kernel IS the opcodes. The Elixir encoding doesn't add features; it subtracts glue.

## What the Elixir Encoding Changes

### 1. Supervision is Not a Library — It's a Language Feature

In JS/TS, the fleet manager had to implement crash detection, restart counters, propagation of exit signals, and backpressure. Every cell carried knowledge of its own supervision. In BEAM, a `Supervisor` with `:rest_for_one` or `:one_for_one` strategy *is* the supervision tree: crashes are kernel-level, restarts are counted in ETS-backed `:counters` (atomically), and exit propagation is a primitive.

**Adopt**: Stop building supervision machinery. Let the supervisor be the topology. Restarts are free; journal the `{:restart, seq: 1}` boundary marker and the Witness counts crashes from receipts.

**Reject**: Custom restart logic, manual process heartbeats, homegrown link tables. The kernel does it.

### 2. Journals Are Not Data Structures — They're Immutable State

The JS version serialized journals to disk after every mutation, and had to re-parse on restart. The Elixir version keeps the journal in the GenServer's immutable state: a crash can never tear an entry because a raise *discards the in-flight message wholesale*. The old state, complete and consistent, survives.

**Adopt**: Journal everything in a prepended list. No locks, no serialization logic. BEAM's process isolation *is* the crash atomicity.

**Reject**: Partial writes, write-ahead logs, corruption recovery code. The runtime handles it.

### 3. Effects Are Fire-and-Forget; Messages Are Receipts

In JS, the effect model had to handle timeouts, retries, and failure modes. The Elixir version sends once and receipts the result: either `:ok` (message sent), `{:error, :missing}` (target doesn't exist), or the send succeeds and the receiver's journal entry is the receipt. A missing effect is a journaled miss, not a sender crash.

**Adopt**: Fire effects without ceremony. The sender journals its intent; the receiver's journal is the authority. Misses are normal and logged.

**Reject**: Retry logic in the sender, timeout handlers, backoff strategies. If a target goes missing, let the topology decide (supervisor restarts it, the link crashes the sender).

### 4. Links Are Bidirectional Acts, Not Configuration

In JS, linking was a configuration step outside the cell's control. In BEAM, a cell *links itself*. Both `link_cells(a, b)` calls happen *within* the cell's execution, journaling each act. The link is a receipted edge; it propagates exit signals as a primitive.

**Adopt**: Cells own their own links. A cell can link to resources, to other cells, to supervisors. The link is journaled; the fabric sees it.

**Reject**: Central link registries or configuration. Links are acts, not state.

## Architectural Implications

### Journal Memory: Persistence Required

The Elixir journal is unbounded in the cell's process state. For long-lived cells (hours, days), this exhausts memory. The Persistence layer (`:dets`-backed) solves this: journal entries spill to disk; on restart, entries before the boundary marker are replayed. This is **not a performance optimization** — it's mandatory for production cells.

**Adopt**: Every production fleet needs the Persistence layer wired. On init, if `persistence: {Persistence, table}` is passed, replayed entries restore the cell's history. Every journal append writes to dets synchronously (costs one disk I/O per state mutation, acceptable because mutations are O(1) locally).

**Reject**: Unbounded in-memory journals. Use Persistence or rotate cells.

### Witness Audits Are Freemium

The Witness verifies every journal hash-chain and sequence boundary by walking every cell's journal. It's *not* an external auditor; it walks the registry. Audits cost O(cells × journal_len), but journal_len is bounded by Persistence. Audits on every request? No. Audits on startup or on anomaly detection? Yes.

**Adopt**: Run audits at key transition points (startup, after restarts, on deploy). The audit is a receipted proof.

**Reject**: Real-time auditing. Witness is a batch reporter.

### Restart Semantics Are Observable

Cells that restart journal `:restart` at seq 1 (the boundary marker). The Witness counts restarts as journaled fact, not inferred state. If a cell restarts 3 times in 5 seconds, the supervisor's `:intensity` backpressure kicks in (default 3/5s) and the cell stays down. The supervisor's decision is observable through the journal.

**Adopt**: Use supervision strategies (`rest_for_one`, `one_for_one`, `one_for_all`) as the only restart lever. Treat supervisor backpressure as a feature (storm brake).

**Reject**: Custom restart loops or dynamic respawn logic. The supervisor is the policy.

## Migration Path from JS/TS

### Phase 1: Port the Opcode Map
The original tit-quilt opcodes (bind, swap, link, effect, view, tick) map directly to BEAM primitives. No new semantics. A cell in JS and a cell in Elixir have the same grammar:

```elixir
# Elixir
Cell.bind(c1, :update, fn %{dials: d} ->
  {:ok, Map.update(d, :count, 0, &(&1 + 1))}
end)

# JS equivalent (same binding contract)
cell.bind("update", async (ctx) => {
  return {dials: {...ctx.dials, count: (ctx.dials.count ?? 0) + 1}};
});
```

**Tactic**: Start by replicating your biggest JS cell (the one with the most bindings and effects) in Elixir, side-by-side. No distributed calls yet. One fleet, one runtime.

### Phase 2: Distribute via Tender
The Tender module solves the "remote supervisor linked to transient rpc" problem. Spawn a Tender on a remote node to own the chain; the rpc returns, but the Tender stays alive.

**Tactic**: For federated fleets (boat swarms, multi-node deployments), spawn chains via `Node.spawn(node, TitQuiltElixir.Tender, :own_chain, [ids, opts])`. The Tender is the bridge; RPC is just a messenger.

### Phase 3: Dual-Stack with Network Bridges
Run JS and Elixir fleets simultaneously. Bridge effects via a simple relay:

- Elixir cell fires effect to JS cell (via message queue)
- JS cell processes it, fires effect back
- Both journal the effect; links propagate via supervisor (Elixir) and custom link manager (JS)

This requires a network effect broker (a GenServer that translates between runtimes), but opcodes don't change.

**Tactic**: Build the broker as a utility GenServer. It's a passthrough with zero business logic. The cells themselves don't know they're in a heterogeneous fleet.

### Phase 4: Retire JS/TS, Keep Opcodes
Once Elixir cells prove more stable (restarts are kernel-level, journals are free, supervision is proven), consolidate onto BEAM. The opcodes stay the same; the implementation is now native to the kernel.

**Tactic**: Flip the bridge so Elixir is primary and JS is read-only (ingestion only). Let JS cells age out; don't replace them, let them stop.

## What *Not* to Bring Over

- **Process discovery registries** (JS) → Use BEAM Registry (already done)
- **Manual restart loops** → Use Supervisor strategies
- **Journaling libraries** → Use immutable state + Persistence layer
- **Effect queues with retry** → Use GenServer.cast (fire-and-forget)
- **Distributed consensus** → Rely on BEAM clustering and Witness audits
- **Custom link tracking** → Use Process.link/1 (kernel primitive)

## Conclusion

The Elixir encoding is not a rewrite; it's a *re-alignment*. The tit-quilt fabric was designed for BEAM but written against Node's grain because the original question was "can a JavaScript runtime host agent aligned to the kernel?" The answer was yes, but expensive. The Elixir version asks "what if the runtime *is* the doctrine?" and finds alignment is free: the opcodes are already there.

Adopt Elixir not because it's faster (it is) or more reliable (it is), but because the kernel *is already the fabric*. Supervision, linking, journaling, witnesses — they're kernel features, not libraries. Build on the primitives; let the runtime do the work.
