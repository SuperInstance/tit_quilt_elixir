defmodule TitQuiltElixir.Persistence do
  @moduledoc """
  Persistent journal using :dets for crash recovery.

  ## Design Decisions

  1. **Single global :dets table per cell lifecycle**: One dets file per cell_id.
     Rationale: isolates failures, simplifies cleanup on cell removal, matches
     the per-cell journal model.

  2. **Synchronous writes during journal/3**: Persistence is call-synchronous
     in the journal() handler (inside Cell.handle_* context). This ensures
     every journaled entry is durable before the GenServer state is persisted
     by BEAM. If dets write fails, the entire cell operation fails, triggering
     supervisor restart — acceptable since recovery will replay from dets.

  3. **Replay before boundary marker**: On cell init, if restart_kind is
     :restart (detected via counters.get > 0), read all dets entries for
     this cell_id where seq < the new start seq (which is 1). Prepend them
     to the new journal. This restores the cell's history across crashes.

  4. **No write-ahead logging**: dets write is atomic at entry level; BEAM
     guarantees immutable state, so crash can only lose the current in-flight
     message (which is fine — it wasn't committed to the cell's journal).

  5. **OTP 27 compat**: :dets is stable; no new gotchas vs OTP 26.

  ## API

  - open/1 — ensure dets file exists and is open for a cell_id
  - write/3 — append entry to dets (called by Cell.journal/3 if persistence is configured)
  - read_before/2 — read all entries for a cell_id before a given seq (for replay)
  - close/1 — close dets table (optional; dets handles crashes gracefully)
  """

  @doc """
  Open or access a dets table for a given cell_id.

  Returns `{:ok, table_ref}` where table_ref is the atom identifying the dets
  table (e.g., :`persistence_cell_alice`).
  """
  def open(cell_id) do
    table = table_name(cell_id)

    # dets:open_file/2 opens if exists, creates if not. Idempotent.
    case :dets.open_file(table, file: String.to_charlist(table_path(table))) do
      {:ok, ^table} -> {:ok, table}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Write a journal entry to dets.

  Called during Cell.journal/3 if `persistence: {Persistence, table}` was
  passed to start_link/1. This is synchronous and must not fail silently.

  Entry is {seq, ts, kind, payload, hash} (5-tuple, same as in-memory journal).
  """
  def write(table, cell_id, {seq, _ts, _kind, _payload, _hash} = entry) do
    :dets.insert(table, {{cell_id, seq}, entry})
  end

  @doc """
  Read all persisted entries for a cell_id with seq < boundary.

  Returns list of 5-tuples {seq, ts, kind, payload, hash} in *oldest-first*
  order (opposite of in-memory journal, which is newest-first).

  Used on cell init to replay history before the restart boundary.
  """
  def read_before(table, cell_id, boundary_seq) do
    # Match all entries for this cell_id with seq < boundary
    match_head = {{cell_id, :"$1"}, :"$2"}
    match_guard = [{:<, :"$1", boundary_seq}]
    match_spec = [{match_head, match_guard, [:"$2"]}]

    case :dets.select(table, match_spec) do
      results when is_list(results) ->
        # Sort by seq (ascending) to get oldest-first order for replay
        results
        |> Enum.map(fn {seq, _ts, _kind, _payload, _hash} = entry -> {seq, entry} end)
        |> Enum.sort(fn {s1, _}, {s2, _} -> s1 < s2 end)
        |> Enum.map(fn {_seq, entry} -> entry end)

      error ->
        []
    end
  rescue
    # dets can raise if table is closed or corrupted; treat as empty
    _ -> []
  end

  @doc """
  Close a dets table. Optional; dets handles process crashes gracefully.
  """
  def close(table) do
    :dets.close(table)
  end

  # ---- internals

  defp table_name(cell_id) do
    :"persistence_#{inspect(cell_id)}"
  end

  defp table_path(table) do
    # Store dets files in a persistent/ subdirectory of the app
    dir = Path.join([File.cwd!(), "persistence"])
    File.mkdir_p!(dir)
    Path.join(dir, "#{table}.dets")
  end
end
