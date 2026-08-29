# QWEN-CODER.md

## Line-by-Line Review – TitQuiltElixir.Cell, Fleet, Witness

### TitQuiltElixir.Cell

#### Critical Issues

- **Line 130**: Truncation in `state.journal` during `:view` response  
  Severity: **Critical**  
  This truncates the full journal for views. Clients expect complete receipts. Either expose full journal or explicitly document truncation semantics.

- **Lines 140–141**: Journal hashing omits crucial metadata  
  Severity: **Critical**  
  Using `phash2({entry, prev_hash})` excludes fields like timestamp from integrity check. An attacker could alter timestamps without detection.

#### Major Issues

- **Line 87**: Unsafe `send(pid, :boom)` bypasses GenServer protocol  
  Severity: **Major**  
  Sending raw messages risks collisions and violates encapsulation. Use `GenServer.cast`.

- **Lines 105–106**: Inconsistent error handling between `crash/1` and `crash_after/2`  
  Severity: **Major**  
  One uses synchronous call (`call`) while another sends raw message (`send`). Unify error handling approach.

#### Minor Issues

- **Line 45**: Duplicate `Process.link/1` calls in `link_cells/2`  
  Severity: **Minor**  
  Redundant linking introduces complexity. Clarify whether both directions are necessary.

- **Lines 118–121**: Counter usage relies on external coordination  
  Severity: **Minor**  
  Reliance on counters for restart detection couples logic tightly to supervision strategy.

### TitQuiltElixir.Fleet

#### Critical Issues

- **Lines 34–37**: Misuse of `:rest_for_one` for unrelated cells  
  Severity: **Critical**  
  Chains imply dependency relationships that may not exist. Document intended causality clearly.

#### Major Issues

- **Line 49**: Shared `counters` across unrelated cells  
  Severity: **Major**  
  Flattened structure should avoid shared mutable state. Consider per-cell tracking instead.

#### Minor Issues

- **Line 27**: Unused variable warning  
  Severity: **Minor**  
  Remove unused variables for cleaner code hygiene.

### TitQuiltElixir.Witness

#### Major Issues

- **Lines 48–50**: No retry mechanism on transient failures  
  Severity: **Major**  
  Witness audits fail-fast rather than gracefully degrading. Implement backoff/retry policies.

#### Minor Issues

- **Line 65**: Hardcoded timeout value  
  Severity: **Minor**  
  Replace magic number with configurable constant.

---

## Production Improvements

In a production BEAM agent runtime:

1. **Crash Recovery** would include persistent storage layers beneath volatile journals, ensuring continuity beyond process lifecycle.
   
2. **Supervision Trees** would enforce stricter isolation boundaries, avoiding side-effects leaking through parent-child dependencies unless explicitly modeled.

3. **Registry Patterns** would leverage distributed registries like Horde for multi-node scenarios, replacing single-node limitations.

4. **Audit Integrity** requires cryptographic commitments—not just hashes—to resist tampering even within compromised nodes.

5. **Memory Growth Mitigation** involves segmenting logs into ring buffers or offloading older entries to durable stores based on retention policies.

6. **Race Conditions Prevention** mandates formal concurrency contracts, especially around shared counters accessed asynchronously.

7. **Link Semantics** benefit from explicit modeling via behaviors defining valid link topologies versus ad-hoc bidirectional linking prone to cycles.

Each critique stems directly from observed implementation choices against idiomatic Elixir practices and theoretical soundness expected in fault-tolerant systems design rooted in BEAM principles.