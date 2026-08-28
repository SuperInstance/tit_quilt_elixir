# SEED-PRO.md
> Deep planner log. No demos. No magic. This is the order we ship production core. You cannot reorder these. You cannot skip one. Every one of these will break something that currently works. That is intentional.

Right now we have a valid proof: the BEAM opcode mapping holds, all 16 prototype tests pass. That is the end of the prototype phase. Nothing below is proving the idea. This is construction of the thing that can run unattended for 1000 days.

---

## Build 1: Persistent Journal Checkpoint
**What**: On clean shutdown, every cell appends its full journal to disk as line-delimited hash entries. On restart, a cell will first replay and cryptographically verify its entire journal before accepting any messages. The Witness will not mark a cell as healthy until replay completes. No compaction. No migration. Just write, read, verify.
**Why next**: This is the single largest lie in the current prototype. All that nice crash safety only exists while the BEAM node is running. Right now every single receipt vanishes when you restart the host. Nothing else matters until history survives a power blip.
**Failure mode**: Replay will hard crash on corrupted journal entries. There will be no automatic repair. There will be no fallback. It will log the exact broken hash and exit. Half the people will complain about this. They are wrong.

## Build 2: CRDT Mergeable Cell Graph
**What**: Links and bindings become delta-CRDTs. Two cells that were offline while establishing separate peer links will merge edges cleanly on reconnection with no coordination, no leader, no consensus vote. Merge is strictly commutative and idempotent. Journal entries get immutable merge markers.
**Why next**: Right now links are only valid inside one running BEAM process. This is not distributed fabric, this is just a fancy process tree. Before we cross any boundaries the graph must be able to exist independent of process lifetimes.
**Failure mode**: Merge will silently drop dangling links to cells that no longer exist anywhere. You will get no notification. This is correct behaviour. It will feel broken. Get used to it.

## Build 3: Elephant Bridge: Dials As Room Fields
**What**: Cell dials are no longer private per-cell state. Dials are published ambient state visible to every cell in the fleet. Any cell may read any dial. Any cell with bind permission may write any dial. All dial writes are journaled. This is the bridge. This is the only thing that makes the bar-as-cells demo actually work.
**Why next**: Everyone wants to jump straight to building the bar. This was the fatal mistake in the JS quilt: you cannot build a shared living space until you have ambient state that does not require explicit message passing. We will not repeat that.
**Failure mode**: There will be no access control on dials. Anyone can turn any knob. This is intentional. ACLs belong in userland, not core. I will reject every PR that adds permissions here.

## Build 4: Untrusted Remote Cell Shell
**What**: Any running cell, on any connected node, can be attached to directly. You can inspect state, read journal, swap bindings, inject ticks, crash it, all live. No central broker. No gateway. Uses native BEAM distribution. No restart required.
**Why next**: You cannot operate this thing if you cannot look inside it while it runs. Hot code reload is a useless party trick unless you can safely reach the running cell to perform the swap. This is the operational interface. Everything else is decoration.
**Failure mode**: This shell will let you crash any cell at any time. There will be no safety guards. No confirm prompt. If you type `crash()` it will crash. This is not a bug. This is the point.

## Build 5: Multi OS Process Fleet Partitioning
**What**: Fleet supervisors can start cells on separate OS processes, separate hosts, separate architectures. Restart semantics propagate correctly across node boundaries. Witness runs distributed audits across all connected nodes. No single root node.
**Why next**: This was the entire reason we rewrote this on BEAM. The JS quilt could never do this. This is the line where it stops being a demo and becomes fabric.
**Failure mode**: Network partitions will not be hidden. Cells will die. Links will break. Restarts will happen. The fabric will never pretend the network is reliable. It will only promise to journal every single thing that broke, exactly when it broke. That is the only promise it makes.

---

One thing I explicitly disagree with the rest of the swarm on: everyone is talking about scaling to 10,000 cells. Don't. For the first six months of production you run a maximum of 127 cells per fleet. Any more and you will paper over failure modes with workarounds instead of fixing the core. We will ship with a hard compile-time limit of 127 cells. You can remove it if you want. But if you do, don't come complaining.

(782 words)