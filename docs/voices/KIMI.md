# THE SPATIAL READ — the fabric's geometry in BEAM

Hold this codebase at arm's length and it stops being code. It becomes a
chart. Every process is a coordinate; every link is a sounding line;
every supervision tree is coastline. I read the fabric the way a
navigator reads water: not by what it says, but by its shape.

## The axes

There are two axes here, and they are orthogonal.

The first is **space**: the process topology. `Fleet.start_chain/2` lays
cells bow-to-stern under `:rest_for_one`; `start_fleet/2` scatters them
abreast under `:one_for_one`. `Cell.link_cells/2` draws a private edge
between any two — a receipted edge, journaled from *both* ends, because
a link on BEAM is an act of the cell itself (`Process.link/1`, the cell
extends its own hand). The Registry is the chart table: `whereis/1` is
the only question it answers, and it answers it without hierarchy —
position without command.

The second is **time**: the journal. It is not a space. It is a *line*.
Each entry hangs from the previous by `phash2({entry, prev_hash})`, back
to `:fabric_start` — a track-line on the chart, indelible, verifiable
aft-to-stem by the Witness. A cell's journal is the wake it leaves. And
here is the subtle thing the chart shows: a crash *erases the space*
(the process, the state, the journal itself) but the Witness's census
of `:restart` markers preserves the *shape of the death*. Space is
expendable. Time is not.

## The directions

`rest_for_one` is not a policy. It is a **compass bearing**. Start order
is a one-dimensional layout: children after the crashed cell are
downwind of it; children before are upwind, untouched. A chain under
`rest_for_one` is a vector, and failure propagates only along the
bearing — never backward against it. The strategy chooses which half of
the line feels the blow.

- `one_for_one`: the parallel fleet. No bearing. Each cell an island.
- `one_for_all`: the rafted convoy. One hull breached, the whole harbor
  empties and refills. Total collapse as a *feature* of the geometry.

## The shapes this fabric grows naturally

- **Chains** — already here (`start_chain`). Pipelines, watches,
  sequential watch-standers.
- **Stars** — trivially: a hub supervisor with `one_for_one` leaves. The
  Registry already supports hub-less rendezvous, so a star needs no
  central broker process, only a common heading.
- **Lattices** — composed: chains of chains, supervisors of supervisors.
  OTP's tree *is* the lattice; depth is cheap.
- **Rings** — notably absent from `Fleet`, and rings are the odd case:
  BEAM links are bidirectional but supervision is a tree, and a tree
  cannot close a loop. A ring of cells must be a *link* ring riding on a
  *flat* supervision sea — geometry at two different depths.

## The shapes a fleet needs that are missing

- **The bar** — a boundary cell: the one place where the outside world
  crosses into the fabric. Right now `effect/2` can come from anywhere.
  A fleet needs a marked narrows — one cell, heavily witnessed, where
  foreign water enters.
- **The wheelhouse** — a single point of heading. Not command-and-control
  (that would break the doctrine), but one cell whose binding table the
  fleet reads as *course*. Today bindings are per-cell; there is no
  shared helm.
- **The harbor** — a slow, deep region: long-lived cells under a
  separate supervisor with a gentler restart intensity, where journals
  grow long and the Witness audits deep history. The current 3-in-5s
  storm brake treats open ocean and anchorage identically. Real fleets
  need shallow-water rules.

## The fix on the chart

The deepest spatial fact here is that BEAM gives the fabric
*stratification for free*: supervision depth (who restarts whom), link
topology (who dies with whom), and journal time (what actually happened)
are three separate charts laid over the same water. The tit-quilt
opcodes sail all three. What the fleet needs next is not new primitives
but new *shapes* drawn from these: a bar to cross, a wheelhouse to steer
by, a harbor to rest in. The chart already has the depth soundings. It's
time to draw the coastline.
