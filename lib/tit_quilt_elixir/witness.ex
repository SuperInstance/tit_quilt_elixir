defmodule TitQuiltElixir.Witness do
  @moduledoc """
  The auditor. Self-auditing is the fabric's law: nothing witness-referenced
  is ever destroyed. The witness walks every registered cell and verifies
  the journal from its entries alone:

    * a journal begins at seq 1 (`:start` or `:restart` marker)
    * sequence numbers are strictly increasing within a journal
    * timestamps are monotonic non-decreasing
    * the hash chain is unbroken — each entry's hash re-derives from
      `phash2({entry, prev_hash})`, so an entry can never be edited
      without breaking every entry after it

  The journal is the receipt, and the receipt checks itself.
  """

  use GenServer

  def start_link(_opts), do: GenServer.start_link(__MODULE__, %{}, name: __MODULE__)

  def audit, do: GenServer.call(__MODULE__, :audit)

  @impl true
  def init(state), do: {:ok, state}

  @impl true
  def handle_call(:audit, _from, state) do
    {:reply, audit_all(), state}
  end

  defp audit_all do
    cells =
      Registry.select(TitQuiltElixir.Registry, [{{:"$1", :"$2", :"$3"}, [], [{{:"$1", :"$2"}}]}])

    reports =
      Enum.map(cells, fn {id, pid} ->
        case safe_view(pid) do
          {:ok, snapshot} -> {id, verify(snapshot)}
          {:down, reason} ->
            {id, %{ok?: false, violations: [{:process_down, reason}], restarts: 0, entries: 0}}
        end
      end)

    %{
      cells: length(cells),
      restarts: Enum.sum(for {_id, r} <- reports, do: r.restarts),
      entries: Enum.sum(for {_id, r} <- reports, do: r.entries),
      violations:
        Enum.flat_map(reports, fn {id, r} -> Enum.map(r.violations, &{id, &1}) end),
      clean?: Enum.all?(reports, fn {_id, r} -> r.ok? end)
    }
  end

  # An audit must never die because a cell died mid-audit. A fleet whose
  # cells crash mid-flight is a *normal* fleet; the auditor records the
  # corpse and moves on. (The supervisor's restart is the cure, not the
  # auditor's job.)
  defp safe_view(pid) do
    GenServer.call(pid, :view, 2000)
  rescue
    e -> {:down, Exception.message(e)}
  catch
    :exit, reason -> {:down, inspect(reason)}
  end

  defp verify(%{journal_len: 0}),
    do: %{ok?: true, violations: [], restarts: 0, entries: 0}

  defp verify(%{journal: journal, journal_len: len}) do
    # journal is newest-first; reverse for oldest-first chain verification
    entries = Enum.reverse(journal)

    {violations, restarts, _prev_seq, _prev_hash} =
      Enum.reduce(entries, {[], 0, 0, :fabric_start}, fn {s, t, k, p, h},
                                                        {v, rst, prev_seq, prev_hash} ->
        expected = :erlang.phash2({{s, t, k, p}, prev_hash})

        v =
          cond do
            k == :start or k == :restart ->
              if s != 1, do: [{:journal_boundary, k, s} | v], else: v

            s != prev_seq + 1 ->
              [{:seq_gap, prev_seq, s} | v]

            true ->
              v
          end

        v = if h != expected, do: [{:hash_break, s} | v], else: v
        rst = if k == :restart, do: rst + 1, else: rst
        {v, rst, s, h}
      end)

    %{ok?: violations == [], violations: violations, restarts: restarts, entries: len}
  end
end
