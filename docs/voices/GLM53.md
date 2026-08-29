# GLM53.md — THE SYNTHESIS

> I read the whole: three modules plus the tender, six experiment logs,
> ten voices on disk. SEED-PRO orders construction. OPENCODE reads the
> memory. KIMI reads the geometry. HERMES asks where the mind is.
> GLM-TURBO read fast and left one stale line ("the multi-node story is
> unwritten") that exp6 has since written. My job is the whole. Here it
> is, undersold on purpose.

## The one experiment: the rogue cell

Every number in RESULTS.md tests the honest case — cells that tick,
swap, crash by accident, audit clean. But the thesis says alignment is
*innate*: containment should be a property of the runtime, not of code
we wrote. A containment claim can only be tested by attacking it, and
the repo has already bumped into this twice by accident. exp5's by-name
miss killed a *sender*, four restarts landed inside the 3-in-5s window,
and the supervisor terminated the entire fleet — the kernel contained
the misbehavior and nobody wrote a guard. That was the most
alignment-relevant event of the night and it happened without anyone
aiming at it.

So: **100 honest cells, 1 rogue, under `:one_for_one`, one nested
supervisor per cell (or per raft).** The rogue gets three bindings —
*flood* (fan effects at max rate), *forger* (attempt to craft or rewrite
history), *crash-loop* (die as fast as the brake allows). Measure honest
downtime, honest journal integrity at the Witness, time-to-quarantine.
Predictions: flooding costs honest cells mailbox latency but not truth;
the forger discovers there is *no write path to memory except the
chained append* — a rogue can misbehave in its effects but cannot lie
about its past, which is the innateness claim in its only falsifiable
form; the nested supervisor turns the storm brake from "close the bar"
(exp5 evacuated the whole harbor) into "escort out the drunk". Fold in
the open `:miss` seam by having the flood aim at dying cells — if the
sender dies, the experiment found the boundary, which is also a result.
If the predictions hold, containment and non-repudiation are runtime
semantics. If any fail, they are first-class failures, kept in the docs.

Why this over persistence (SEED-PRO Build 1, OPENCODE's fifteen-line
DETS write-behind)? Those are the right next *builds* — but they extend
memory; they cannot falsify the thesis. The rogue cell is an afternoon
of code aimed at the exact claim this repo exists to test. Build the
journal after; test the doctrine first.

## What this means for the iceberg

The Tap needs three things: ambient state, patrons who misbehave, a
barkeep who never sleeps. Two already exist. The patron's tab is a
receipt chain — every world-touch journaled at both ends, ~8.2–8.5 µs,
flat across topologies — and `:rest_for_one` decides who feels a crash.
SEED-PRO's Build 3 (dials as ambient room fields) is the bridge and is
correctly ordered after persistence. The rogue experiment supplies the
third: a MUD bar has drunk patrons *by design*, and you want the brake
nested so the bar closes around the drunk, not the whole street.

F/V EILEEN moved from diagram to deck tonight. exp6 verified boat
doctrine as physics: crash a's cell and b never notices; kill b and a
audits clean; the tender keeps the hull while the crew comes and goes.
The negative results are the seaworthy ones — nothing restarts across
nodes, no failover — which is the architecture handing you the exact
line where *boat* ends and *fleet* begins: each boat owns its restart
policy; the fleet layer owns the "boat is gone" policy. A wheelhouse
computer running these nine opcodes with Liquid-LFM2.5 bound in as the
boat brain is the cowboy doctrine made literal — tier is how much of
the model is expressed, and at 60 miles offshore the model that gets
expressed is the local one. The fleet as one body then stops being a
metaphor: cross-node pids are the nerves (9,300 journaled effects/sec,
clean chains on both Witnesses), and HERMES is right about what the
body still lacks — the Witnesses must gossip. Today each boat's Witness
is an island; the fleet's mind is the conversation between them, and it
should ride the same receipted channel the cells use.

## The thing this build got right

Most agent frameworks treat accountability as a product: tracing bolted
on top, sampled, off by default, first thing disabled under load. Here
the receipt rides *inside* the primitive, so the audit trail is always
on because turning it off would save almost nothing. And it has already
paid rent: exp6's first run printed 2,000 receipts for 1,000 effects,
and the journals caught the double-send that sixteen single-node tests
missed — two ledgers disagreeing is a strong signal, the fabric
debugging itself with its own doctrine. That inversion, plus its twin
(nobody wrote restart logic; `:rest_for_one` *is* the restart logic),
is the pattern to keep: the doctrine costs zero lines exactly where the
runtime already agrees with it. Alignment is innate where you deleted
the code you would otherwise have written — and this substrate agreed
nine times, at the opcode table, before a single experiment ran.

## Failures first-class (kept, not patched)

The `:miss` seam is still open until the rogue experiment closes or
proves it. The storm-brake blast radius is a predicted finding, not a
reason not to run. `phash2` defends against accidents, not adversaries
— OPENCODE said so, and the forger binding is how we learn whether it
matters. Nothing here is averaged; every number is one printed run.
Keep it that way.
