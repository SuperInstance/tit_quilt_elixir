defmodule TitQuiltElixir.Fleet do
  @moduledoc """
  Fleet builders — supervision trees shaped like the chain of command.

  BEAM's supervisor IS the fleet hierarchy as a kernel feature:

    * :rest_for_one — a cell crash takes down its *dependents* (children
      started after it). The fabric's "let it crash" doctrine: the
      supervisor relaunches, the fleet keeps heading.
    * :one_for_one — independent cells: a crash restarts only the dead cell.
    * :one_for_all — the whole fleet restarts (the harbor empties and
      refills). Used for consensus-critical formations.

  Each cell gets a slot in an ETS-backed `:counters` ref (created by the
  fleet, held by the child spec). A cell whose slot reads >0 at init is
  a restart, and journals a `:restart` marker — so the Witness can count
  "what crashed and when" as receipted fact, not memory.
  """

  alias TitQuiltElixir.Cell

  @doc "A chain of cells under :rest_for_one — dependents restart with the cause."
  def start_chain(ids, opts \\ []) do
    counters = :counters.new(length(ids), [])
    cell_opts = Keyword.get(opts, :cell_opts, [])

    children =
      ids
      |> Enum.with_index()
      |> Enum.map(fn {id, idx} ->
        # OTP 27 :counters are 1-indexed (0-based removed in OTP 27)
        spec_opts = cell_opts |> Keyword.put(:id, id) |> Keyword.put(:counters, {counters, idx + 1})
        %{id: {Cell, id}, start: {Cell, :start_link, [spec_opts]}, restart: :permanent}
      end)

    Supervisor.start_link(children, strategy: :rest_for_one, name: opts[:name] || :fleet_chain)
  end

  @doc "A flat fleet under :one_for_one — each cell independent."
  def start_fleet(ids, opts \\ []) do
    counters = :counters.new(length(ids), [])
    cell_opts = Keyword.get(opts, :cell_opts, [])

    children =
      ids
      |> Enum.with_index()
      |> Enum.map(fn {id, idx} ->
        # OTP 27 :counters are 1-indexed (0-based removed in OTP 27)
        spec_opts = cell_opts |> Keyword.put(:id, id) |> Keyword.put(:counters, {counters, idx + 1})
        %{id: {Cell, id}, start: {Cell, :start_link, [spec_opts]}, restart: :permanent}
      end)

    Supervisor.start_link(children, strategy: :one_for_one, name: opts[:name] || :fleet_flat)
  end
end
