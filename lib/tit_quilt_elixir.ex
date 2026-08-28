defmodule TitQuiltElixir do
  @moduledoc """
  TIT-QUILT-ELIXIR — the universal compute fabric encoded in BEAM.

  One thesis: **the agentic alignment is innate when the runtime already
  is the doctrine.** The tit-quilt opcodes (qm_bind / link / effect /
  view / tick) are not features to build here — they are BEAM primitives
  with different names:

      fabric            BEAM
      -----             ----
      qm_bind           function binding (as data, swapable live)
      link              Process.link/1 (exit propagation)
      effect            send/2 (the only world-touch)
      view              GenServer.call (receipted read)
      tick              message + monotonic_time (heartbeat)
      let it crash      supervision tree (restart is a kernel feature)
      crash-safe journal immutable state (a raise can never tear an entry)
      hot reload        bindings-as-data (swap without stopping the cell)
      witnesses         hash-chained journal, self-auditing

  The JS prototype (tit-quilt) had to *build* a grid runtime on Node's
  event loop — hand-rolled restart logic, journals, and message buses.
  BEAM ships those as the semantics of the machine. The experiments in
  `experiments/` and the docs in `docs/` measure what that buys.
  """

  alias TitQuiltElixir.{Cell, Fleet, Witness}

  defdelegate start_cell(opts), to: Cell, as: :start_link
  defdelegate bind(cell, name, fun), to: Cell
  defdelegate swap(cell, name, fun), to: Cell
  defdelegate link(a, b), to: Cell, as: :link_cells
  defdelegate effect(target, msg), to: Cell
  defdelegate view(cell), to: Cell
  defdelegate tick(cell), to: Cell
  defdelegate crash(cell), to: Cell
  defdelegate crash_after(cell, n), to: Cell
  defdelegate start_chain(ids, opts \\ []), to: Fleet
  defdelegate start_fleet(ids, opts \\ []), to: Fleet
  defdelegate audit, to: Witness
end
