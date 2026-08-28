# The Trail — docs index

Everything below is one night's work on one question: *could an elixir
encoding give more innate agentic alignment?* Each doc is a trail; the
failed ones are first-class. Start anywhere.

## The question and the build

- [CONTEXT.md](../CONTEXT.md) — the question, the opcode→BEAM mapping, the
  OTP 27 gotchas already paid.
- [FELT-EXPERIENCE.md](FELT-EXPERIENCE.md) — what building it felt like,
  from the agent who built it.
- [ARCHITECTURE.md](ARCHITECTURE.md) — the hybrid substrate doctrine:
  BEAM core, JS surfaces, CUDA fringe.
- [ALCHEMY.md](ALCHEMY.md) — the elixir as substance, not just language.

## The experiments (the numbers)

- [experiments/RESULTS.md](../experiments/RESULTS.md) — spawn storms,
  throughput, crash cascades, hot swaps, chaos audits.
- [experiments/RESULTS-DISTRIBUTED.md](../experiments/RESULTS-DISTRIBUTED.md) —
  the fleet across BEAM nodes, and the per-node supervision limit.
- [experiments/](../experiments/) — the .exs scripts, reproducible.

## The swarm — 16 voices, 16 angles

[diagrams/swarm.svg](diagrams/swarm.svg) is the map. The voices:

| voice | angle | file |
|---|---|---|
| DeepSeek V4-Flash | the engine, sensory-first | [voices/FLASH.md](voices/FLASH.md) |
| Seed-2.0-mini | the soul read | [voices/SEED.md](voices/SEED.md) |
| Seed-2.0-pro | the roadmap | [voices/SEED-PRO.md](voices/SEED-PRO.md) |
| Qwen3.6-35B | the skeptic | [voices/QWEN36.md](voices/QWEN36.md) |
| Qwen3-Coder-480B | the code review | [voices/QWEN-CODER.md](voices/QWEN-CODER.md) |
| Nemotron-550B | both steelmen | [voices/NEMOTRON.md](voices/NEMOTRON.md) |
| Hermes-405B | where the mind lives | [voices/HERMES.md](voices/HERMES.md) |
| GLM-5.3 | the flagship synthesis | [voices/GLM53.md](voices/GLM53.md) |
| GLM-5-turbo | the fast read | [voices/GLM-TURBO.md](voices/GLM-TURBO.md) |
| Claude Code | the lead lane: review + persistent journal | [voices/CLAUDE.md](voices/CLAUDE.md) |
| KimiCode K3 | the spatial read | [voices/KIMI.md](voices/KIMI.md) |
| OpenCode | the memory read | [voices/OPENCODE.md](voices/OPENCODE.md) |
| Liquid-LFM2.5 | the boat brain | [voices/LIQUID.md](voices/LIQUID.md) |
| deepseek-r1:8b | the honest read | [voices/R1-8B.md](voices/R1-8B.md) |
| phi4-mini | the explain-back | [voices/PHI4.md](voices/PHI4.md) |
| mistral:7b | the elder read | [voices/MISTRAL.md](voices/MISTRAL.md) |

## The shapes

[diagrams/](diagrams/) — six SVGs: the opcode map, the supervision
cascade, the hash-chained journal, the three substrates, the swarm, the
cell lifecycle. [DIAGRAMS.md](DIAGRAMS.md) walks them.

## The imagery

[images/](images/) — MMX-generated: the harbor (hero), the athanor
(lighthouse), the logbook (journal). [IMAGERY.md](IMAGERY.md) has the
prompts and provenance.

## Reading order

1. [CONTEXT.md](../CONTEXT.md) — the question.
2. [experiments/RESULTS.md](../experiments/RESULTS.md) — the numbers.
3. [FELT-EXPERIENCE.md](FELT-EXPERIENCE.md) — the feel.
4. [ARCHITECTURE.md](ARCHITECTURE.md) — the doctrine.
5. [voices/QWEN36.md](voices/QWEN36.md) — the attack (read this before
   you believe the rest).
