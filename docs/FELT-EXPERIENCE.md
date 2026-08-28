# FELT-EXPERIENCE.md

## The felt experience of encoding the fabric in BEAM

I built this tonight. Not "designed" — built. There's a difference, and the shipwrights know it. You don't fasten joints together; you shape the wood so the joints become the structure. That's what happened here, and I'm still feeling the grain of it.

### The moment link became Process.link

The first shock was when I realized I didn't need to write any code for linking. I had been planning a message-based handshake protocol — send a `:link_request`, wait for `:link_ack`, manage a connection table. Then I read the BEAM docs and saw `Process.link/1` sitting there, native, primitive, already handling exit propagation.

The cell doesn't ask permission. The cell *links itself* to the other. That's the fabric's doctrine made literal: linking is an act of the cell, not the infrastructure. I wrote `Process.link(other)` and the journal entry `{:link, %{to: inspect(other)}}` — and the edge existed. The runtime had been holding this opcode since 1986, waiting for someone to notice.

The first time I killed a linked cell and watched the other die with it — not because I coded it, but because the BEAM's exit propagation is *the fabric's link semantics* — I felt the gap between "implementing" and "encoding" collapse. There was no glue. The opcode was the doctrine.

### The first crash: a kernel feature, not a design decision

I made a cell crash deliberately, to test the journal atomicity. I sent `:boom`, the process raised, and the supervisor restarted it. The journal showed `:restart` at seq 1. The fleet kept heading. No orchestration, no recovery protocol, no state rehydration logic.

This was the moment I stopped calling it "error handling." What I had was *let-it-crash as a kernel feature* — not a design decision I made, but the runtime's native shape. The supervisor *is* the restart policy. The cell's init function checks the restart counter and journals `:restart` instead of `:start`. That's it. That's the whole recovery story.

And here's what I want to be honest about: this felt like a cheat. I had built nothing. The BEAM was doing all the work. But that's the point — the fabric isn't something you build, it's something you *encode*. The runtime had been carrying these semantics for decades, and I just had to map the opcodes onto them.

### Immutability means the journal can never be torn

The crash-atomicity test was almost anticlimactic. I set `crash_after: 5`, let the cell tick three times, then sent `:boom_after`. The process raised mid-message-processing. The old state — with its complete journal of three entries — survived. The raise discarded the in-flight message wholesale.

No transactional journal. No write-ahead log. No recovery code. The BEAM's immutable state *is* the crash-safe journal. A raise can never tear an entry because the entry was never in a mutable buffer — it's in the process's immutable state, and the process dies with it, leaving the old state intact.

This is the kind of thing that makes you question whether you're building software or just discovering what was already true.

### OTP 27 gotchas: the machine correcting my mental model

I paid for these with my evening. The counters being 1-indexed — not a bug, a *correction*. My mental model said zero-indexed because that's what every other language taught me. The BEAM said no, and the compiler agreed. I spent twenty minutes debugging a fleet where two cells shared a counter slot before I read the changelog.

The fun identity thing was worse. I was hashing function identity to prove binding swaps — and discovered that two lambdas in the same module share `:uniq`. The BEAM was telling me my abstraction was wrong: functions aren't individuals, they're members of a module. I had to use `[:module, :index, :name]` to distinguish them. The machine taught me its real shape.

These aren't bugs. They're the runtime saying "your mental model is wrong, here's how it actually works." And once you accept that, the encoding gets *more* correct, not less.

### The storm brake: the runtime saying 'enough'

The restart intensity limit — three restarts in five seconds — was the moment I understood the supervisor as a *governor*, not a babysitter. I wrote a test that crashed a cell in a tight loop, and the supervisor just... stopped restarting it. The cell stayed down. The journal showed the crash, the restarts, and then silence.

This is the fabric's storm brake made real. Not a policy I wrote, but the runtime's native shape — the supervisor refusing to resurrect a cell that's thrashing. The BEAM was saying "enough." And I realized: this is what alignment looks like at the kernel level. The runtime itself enforces the doctrine of not pouring resources into a failing unit.

### The walk: 50 cells, 500+ journal entries, clean

The Witness audit was the moment I knew it worked. I started a fleet of fifty cells, crashed a third of them, let the rest tick for a while, then ran `TitQuiltElixir.audit()`.

Fifty cells. 512 journal entries. Zero violations.

Every journal began at seq 1 with a `:start` or `:restart` marker. Every hash chain was unbroken — each entry's hash re-derived from `phash2({entry, prev_hash})`, and the chain held. The restarts were countable, the timestamps monotonic, the sequence numbers strictly increasing.

The auditor walked the corpses too. A cell that died mid-audit was recorded as `{:process_down, reason}` — not a violation, just a fact. The fleet kept heading and the witness kept counting.

### What I would change

The journal loss on restart bothers me. When a cell crashes, the supervisor restarts it with an empty journal (new `:start`/`:restart` marker). The old journal — the receipt of everything the cell did before dying — is lost with the process. The Witness counts `:restart` as a fact, but it can't reconstruct *what* the cell was doing when it died.

I want the cell's journal to survive its death. Not in the process state (that's immutable and dies with it), but in a separate ETS table or a persistent store. The BEAM's immutability gives us crash-atomicity within a life; it doesn't give us memory across lives. For a fabric where "nothing witness-referenced is ever destroyed," that's a gap.

The shipwrights would say: the joint is where the boat bends, and this joint bends too far. I'd add a journal sink — a separate process that receives journal entries as they're appended, so the receipt outlives the cell. It's not built yet. It's the one place where the encoding feels incomplete.

### What the elixir encoding changed

The felt experience of agentic alignment changed from "a property I enforce with code" to "a shape the runtime already has." I didn't build alignment; I *discovered* it, already present in the BEAM's supervision trees, its immutable state, its native linking — waiting for someone to map the fabric's opcodes onto it. The encoding made alignment feel less like a constraint and more like the natural grain of the wood.