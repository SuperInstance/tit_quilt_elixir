# TIT-QUILT-ELIXIR — build context (2026-08-28, the Elixir night)

## The question (Casey)
"Could an elixir encoding give more innate agentic alignment. Experience
yourself through building and using and experiments."

## The thesis under test
BEAM/OTP's primitives ARE the fabric's opcodes — alignment is innate when
the runtime already is the doctrine:

| fabric           | BEAM                                      |
|------------------|-------------------------------------------|
| qm_bind          | function binding as data (swapable live, receipted) |
| link             | Process.link/1 (exit propagation; the act of linking is the cell's own) |
| effect           | send/2 (the only world-touch; purity boundary) |
| view             | GenServer.call (receipted read)           |
| tick             | cast + System.monotonic_time (heartbeat)  |
| let it crash     | supervision tree (restart is a kernel feature, journaled as :restart) |
| crash-safe journal | immutable state (a raise can never tear an entry) |
| witnesses        | hash-chained journal + Witness.audit      |
| storm brake      | supervisor restart intensity (3/5s default) |

## Repo facts
- Repo: `/home/eileen/projects/tit_quilt_elixir` (Elixir 1.18.3 / OTP 27,
  rootless deb-extract install)
- Toolchain: `source ~/.config/fleet/beams.env` in EVERY exec (non-interactive
  shells don't read .bashrc)
- API: `TitQuiltElixir.{bind, swap, link, effect, view, tick, crash,
  crash_after, start_chain, start_fleet, audit}` (see lib/ docs; Cell, Fleet,
  Witness modules)
- Cells: journal = [{seq, ts, kind, payload, hash}], newest-first, hash chains
  to previous (phash2); seq starts at 1 (:start or :restart marker)
- Tests: 16/16 passing; `mix compile --warnings-as-errors` clean
- Mix run: `mix run path/to/script.exs` (app starts: Registry + Witness)

## OTP 27 gotchas already paid (do not re-learn)
1. `:counters` are **1-indexed** now (0-based removed in OTP 27)
2. `:erlang.fun_info(fun)[:uniq]` and `[:new_uniq]` are **per-module**, not
   per-fun — two lambdas in one module collide. Distinguish with
   `[:module, :index, :name]`
3. `Registry.whereis_name/2` doesn't exist; use Registry.lookup
4. `Process.link/2` doesn't exist; a process links itself (`Process.link/1`)
5. `:erlang.phash2({entry, prev_hash})` for journal chaining

## The broader fleet (for context in docs)
- tit-quilt (JS/TS): grid runtime on Node — had to BUILD restart logic,
  journals, message buses by hand
- CUDA-QUILT: PTX consensus math; emergent finding — consensus needs
  ~909 lanes ≈ BOAT SCALE
- The iceberg: The Tap (agentic MUD bar on CF) → F/V EILEEN (same arch on
  real hardware) → the fleet as one body
- Doctrines: tapestry (failures first-class), cowboy (45 boats, same qm
  opcodes on every boat, tier = how much of the model is expressed),
  shipwright (creative work built like a boat; joints over fasteners),
  archive-by-rename (never destroy)

## Doc style (Casey 2026-08-26): UNDERSLL, OVERDELIVER
README never sells — matter-of-fact statements of what's verified, with
offhand links. The linked docs are the holy-shit moments. Failures first-class.
