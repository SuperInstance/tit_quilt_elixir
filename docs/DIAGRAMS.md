# Diagrams

Six SVG diagrams, all generated locally (no external assets). Every one
states a measured fact or a mapped relation — none is decorative.

## 1. [opcode-map.svg](diagrams/opcode-map.svg)
The thesis in one picture: each fabric opcode is a BEAM primitive with a
different name. qm_bind → bindings-as-data, link → Process.link/1,
effect → send/2, view → GenServer.call, tick → cast + monotonic_time,
let-it-crash → supervision tree. The bottom strip is the claim: crash-safe
journals, witnesses, the storm brake, hot reload — all runtime semantics.

## 2. [supervision.svg](diagrams/supervision.svg)
The chain of command as a kernel feature. rest_for_one: B crashes, C/D/E
restart with it (measured: 11 cells in 45.3 ms, exp3), A untouched. The
supervisor's restart intensity (3 per 5s) is the storm brake — exceed it
and the harbor empties. The witness audit counts the restarts as
receipted facts.

## 3. [journal.svg](diagrams/journal.svg)
The receipt that checks itself. Every entry hash-chains to the previous
(phash2({entry, prev_hash})), stamped with monotonic time. Edit any entry
and every hash after it breaks — the auditor re-derives the chain from
the entries alone. Crash mid-life? The journal cannot tear: a message
either fully commits or not at all.

## 4. [substrates.svg](diagrams/substrates.svg)
The hybrid doctrine: BEAM core (the fleet: cells, supervision,
distribution), JS surfaces (Workers/browser/the bar's front doors), CUDA
fringe (the consensus math at warp scale). The convergence line: CUDA
measured consensus at ~909 lanes ≈ boat scale; BEAM is the runtime built
for many small communicating processes = boats. The runtime chose the
scale the math did.

## 5. [swarm.svg](diagrams/swarm.svg)
Sixteen models experienced the same prototype through their own APIs and
wrote their own docs. Cloud (10 voices across DeepSeek/DeepInfra/z.ai),
CLI agents (Claude Code lead lane, KimiCode, OpenCode), local Ollama (4).
The pattern is the finding: disagreement is data.

## 6. [lifecycle.svg](diagrams/lifecycle.svg)
Solve et coagula, stated plainly: start → bind → live → crash → reborn
with a :restart marker. The crash is part of the record, not an erasure.
The alchemy is not a metaphor bolted onto the runtime — it is what the
runtime does.

## Why SVG

Inline SVG, semantic colors, no external fonts or assets — renders in any
markdown viewer, prints clean, diffs in git. Editable by hand or by any
model in the swarm.
