defmodule TitQuiltElixir.Cell do
  @moduledoc """
  A cell — the fabric's unit of agency, encoded in BEAM.

  The tit-quilt opcodes map onto BEAM primitives with zero glue:

      qm_bind  -> the cell's binding table (data, not code — swapable at runtime)
      link     -> Process.link/1  (native BEAM exit propagation)
      effect   -> send/2          (EFFECT is the only world-touch; purity boundary)
      view     -> GenServer.call  (receipted read of cell state)
      tick     -> GenServer.cast  (heartbeat: run bindings, stamp journal)

  Every state mutation is appended to an immutable, hash-chained journal
  stamped with `System.monotonic_time/1`. A crash can never tear an entry:
  the journal lives in the process's immutable state, and a raise discards
  the in-flight message wholesale — the old state (and its complete
  journal) survives. That is BEAM's version of the fabric's crash-safe
  journal, and it costs zero code: it is the semantics of the runtime.
  """

  use GenServer

  @type entry :: {non_neg_integer(), integer(), atom(), map()}

  # ------------------------------------------------------------------ API

  def start_link(opts) do
    id = Keyword.fetch!(opts, :id)
    GenServer.start_link(__MODULE__, opts, name: via(id))
  end

  def via(id), do: {:via, Registry, {TitQuiltElixir.Registry, id}}

  def whereis(id) do
    case Registry.lookup(TitQuiltElixir.Registry, id) do
      [{pid, _}] -> pid
      [] -> nil
    end
  end

  # qm_bind — bind a named function into the cell. Journaled.
  def bind(cell, name, fun), do: GenServer.call(pid!(cell), {:bind, name, fun})

  # hot swap — replace a binding without stopping the cell. Journaled
  # with the old binding's identity, so the receipt proves what changed.
  def swap(cell, name, fun), do: GenServer.call(pid!(cell), {:swap, name, fun})

  # link — native BEAM link. Exit signals propagate: if one cell dies,
  # its linked neighbor does too (unless trapping). The LINK opcode is an
  # act of the cell: each cell links *itself* to the other, and the act
  # is journaled — a receipted edge in the fabric.
  def link_cells(a, b) do
    pa = pid!(a)
    pb = pid!(b)
    GenServer.call(pa, {:link_to, pb})
    GenServer.call(pb, {:link_to, pa})
    :ok
  end

  # effect — the only world-touch. Fire-and-forget message; sender
  # journals it (receipt), receiver journals the arrival if it recognizes
  # an instruction ({name, args} where name is a bound function).
  # A world-touch that cannot find its target is a MISS, not a crash:
  # returns {:error, :missing} instead of raising — the sender survives
  # and (if it is a cell) receipts the miss in its journal.
  def effect(target, msg) do
    case resolve(target) do
      nil -> {:error, :missing}
      pid ->
        send(pid, {:effect, self(), msg})
        :ok
    end
  end

  # view — receipted read of the cell's state snapshot.
  def view(cell), do: GenServer.call(pid!(cell), :view)

  # tick — advance the cell's clock: run bindings, journal, fire effects.
  def tick(cell), do: GenServer.cast(pid!(cell), :tick)

  # let-it-crash — raise inside the cell. The supervisor restarts it.
  # The old journal is lost with the process; the restart is witnessed.
  def crash(cell) do
    pid = pid!(cell)
    send(pid, :boom)
    :ok
  end

  # Force a crash *between* state changes to prove journal atomicity.
  def crash_after(cell, n_ticks) do
    pid = pid!(cell)
    send(pid, {:boom_after, n_ticks})
    :ok
  end

  defp resolve(pid) when is_pid(pid), do: pid

  defp resolve(id) when is_atom(id) or is_binary(id), do: whereis(id)

  defp resolve(_), do: nil

  defp pid!(pid) when is_pid(pid), do: pid

  defp pid!(id) when is_atom(id) or is_binary(id) do
    case whereis(id) do
      nil -> raise "cell #{inspect(id)} not found"
      pid -> pid
    end
  end

  # ------------------------------------------------------------- GenServer

  @impl true
  def init(opts) do
    id = Keyword.fetch!(opts, :id)
    dials = Keyword.get(opts, :dials, %{})
    bindings = Keyword.get(opts, :bindings, %{})
    persistence = Keyword.get(opts, :persistence)

    {restart_kind, counters} =
      case Keyword.get(opts, :counters) do
        {ref, idx} ->
          # Fleet gave us a restart counter slot: >0 reads mean the cell
          # has lived before — this init is a supervisor restart.
          prev = :counters.get(ref, idx)
          :counters.add(ref, idx, 1)
          {if(prev > 0, do: :restart, else: :start), {ref, idx}}

        nil ->
          {:start, nil}
      end

    state = %{
      id: id,
      dials: dials,
      bindings: bindings,
      journal: [],
      seq: 0,
      last_ts: System.monotonic_time(:microsecond),
      prev_hash: :fabric_start,
      crash_after: nil,
      counters: counters,
      persistence: persistence
    }

    # If restarting, restore journal from persistent store before the boundary
    state =
      if restart_kind == :restart and persistence do
        restore_persisted_journal(state)
      else
        state
      end

    {:ok, journal(state, restart_kind, %{pid: inspect(self())})}
  end

  @impl true
  def handle_call({:bind, name, fun}, _from, state) do
    state = journal(state, :bind, %{name: name, arity: fun_arity(fun)})
    {:reply, :ok, put_in(state.bindings[name], fun)}
  end

  def handle_call({:swap, name, fun}, _from, state) do
    old = Map.get(state.bindings, name, :unbound)
    state =
      state
      |> journal(:swap, %{name: name, old: binding_identity(old), new: binding_identity(fun)})
    {:reply, :ok, put_in(state.bindings[name], fun)}
  end

  def handle_call({:link_to, other}, _from, state) do
    # Link *this* process to the other cell: the act of linking is the
    # cell's own, and it is witnessed in the journal.
    Process.link(other)
    {:reply, :ok, journal(state, :link, %{to: inspect(other)})}
  end

  def handle_call(:view, _from, state) do
    snapshot = %{
      id: state.id,
      dials: state.dials,
      bindings: Map.keys(state.bindings),
      seq: state.seq,
      last_ts: state.last_ts,
      pid: self(),
      # full journal: the receipt. Nothing witness-referenced is destroyed.
      journal: state.journal,
      journal_tail: Enum.take(state.journal, 8),
      journal_len: length(state.journal)
    }
    {:reply, {:ok, snapshot}, state}
  end

  def handle_call({:set_dials, dials}, _from, state) do
    state = journal(state, :set_dials, %{dials: dials})
    {:reply, :ok, %{state | dials: dials}}
  end

  @impl true
  def handle_cast(:tick, state) do
    {:noreply, run(state, :tick)}
  end

  @impl true
  def handle_info(:boom, state) do
    raise "cell #{inspect(state.id)} crashed — let it crash"
  end

  def handle_info({:boom_after, n}, state) do
    # Crash only after n more ticks, mid-life, to prove journal atomicity.
    {:noreply, %{state | crash_after: n}}
  end

  def handle_info({:effect, from, {name, _args}}, state) when is_map_key(state.bindings, name) do
    # A message that names a bound function is an invocation: the cell
    # reacts as if ticked, but the receipt says why (cause: effect from).
    state = journal(state, :effect_run, %{from: inspect(from), name: name})
    {:noreply, run(state, {:effect, from, name})}
  end

  def handle_info({:effect, from, msg}, state) do
    {:noreply, journal(state, :received, %{from: inspect(from), msg: inspect(msg)})}
  end

  def handle_info(_other, state), do: {:noreply, state}

  # ------------------------------------------------------------- internals

  defp run(state, cause) do
    ts = System.monotonic_time(:microsecond)
    {dials, effects} =
      Enum.reduce(state.bindings, {state.dials, []}, fn {name, fun}, {d, acc} ->
        case safe_call(fun, %{dials: d, ts: ts, last_ts: state.last_ts, cell: state.id}) do
          {:ok, new_dials, effs} -> {new_dials, acc ++ effs}
          {:ok, new_dials} -> {new_dials, acc}
          {:error, reason} -> {d, acc ++ [{:error, name, reason}]}
        end
      end)

    state = journal(state, cause, %{
      dials: dials,
      effects: Enum.map(effects, &effect_receipt/1),
      effect_results:
        Enum.map(effects, fn
          {target, msg} -> {effect_receipt({target, msg}), effect(target, msg)}
          other -> other
        end)
    })
    state = %{state | dials: dials, last_ts: ts}

    # Crash-atomicity drill: if a crash was armed, die after this tick's
    # journal entry is complete. A raise can never tear an entry — the
    # immutable state either fully committed this message or not at all.
    state =
      case state.crash_after do
        n when is_integer(n) and n <= 1 ->
          raise "cell #{inspect(state.id)} crashed mid-life after #{state.seq} journaled entries"

        n when is_integer(n) ->
          %{state | crash_after: n - 1}

        _ ->
          state
      end

    # EFFECT is the only world-touch — fired ONCE, during the effect_results
    # capture above (each {target, msg} sends and records :ok). The old
    # trailing send loop is removed: with it, every effect fired twice
    # (found in exp6 — receivers journaled 2 arrivals per 1 intended effect).

    state
  end

  defp safe_call(fun, ctx) when is_function(fun, 1) do
    case fun.(ctx) do
      {:ok, dials, effects} -> {:ok, dials, effects}
      {:ok, dials} -> {:ok, dials}
      other -> {:error, inspect(other)}
    end
  rescue
    e -> {:error, Exception.message(e)}
  catch
    kind, reason -> {:error, "#{kind}: #{inspect(reason)}"}
  end

  defp journal(state, kind, payload) do
    seq = state.seq + 1
    ts = System.monotonic_time(:microsecond)
    entry = {seq, ts, kind, payload}
    hash = :erlang.phash2({entry, state.prev_hash})
    full_entry = {seq, ts, kind, payload, hash}

    # Persist to dets if configured
    if state.persistence do
      {module, table} = state.persistence
      module.write(table, state.id, full_entry)
    end

    %{state | seq: seq, last_ts: ts, journal: [full_entry | state.journal], prev_hash: hash}
  end

  defp restore_persisted_journal(state) do
    case state.persistence do
      {module, table} ->
        # Boundary is seq 1 (the :restart marker will be seq 1 after init)
        # Read all entries from dets with seq < 1, which will be from previous life
        restored = module.read_before(table, state.id, 1)
        # Restored is oldest-first; reverse to newest-first for the journal
        new_journal = Enum.reverse(restored)
        # Update prev_hash to chain from the last restored entry (if any)
        prev_hash =
          case Enum.reverse(new_journal) do
            [entry | _] -> {:erlang.phash2({entry, :fabric_start}), entry}
            [] -> :fabric_start
          end
        # For multiple entries, re-chain the hashes
        {final_journal, final_hash} =
          if new_journal != [] do
            Enum.reduce(new_journal, {[], :fabric_start}, fn {s, t, k, p, _h}, {acc, prev_h} ->
              recalc_hash = :erlang.phash2({{s, t, k, p}, prev_h})
              {[{s, t, k, p, recalc_hash} | acc], recalc_hash}
            end)
          else
            {[], :fabric_start}
          end
        max_seq = if final_journal != [], do: elem(hd(final_journal), 0), else: 0
        %{state | journal: final_journal, seq: max_seq, prev_hash: final_hash}

      nil ->
        state
    end
  end

  defp fun_arity(fun) when is_function(fun), do: :erlang.fun_info(fun)[:arity]
  defp fun_arity(_), do: :unknown

  defp binding_identity(nil), do: nil
  defp binding_identity(:unbound), do: :unbound
  defp binding_identity(fun) when is_function(fun) do
    info = :erlang.fun_info(fun)
    # OTP 27 quirk: :uniq AND :new_uniq are per-module, not per-fun — two
    # lambdas in one module collide. index + name distinguish them.
    {:fun, info[:module], info[:index], info[:name]}
  end
  defp binding_identity(other), do: inspect(other)

  defp effect_receipt({target, msg}), do: {inspect(target), inspect(msg)}
  defp effect_receipt(other), do: inspect(other)
end
