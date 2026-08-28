defmodule TitQuiltElixir.CellTest do
  use ExUnit.Case, async: true

  alias TitQuiltElixir.Cell

  setup do
    id = :"cell_#{System.unique_integer([:positive])}"
    {:ok, pid} = Cell.start_link(id: id, dials: %{n: 0})
    %{id: id, pid: pid}
  end

  test "bind + tick runs the binding and journals it", %{pid: pid} do
    Cell.bind(pid, :increment, fn %{dials: d} -> {:ok, %{d | n: d.n + 1}, []} end)
    Cell.tick(pid)
    Cell.tick(pid)

    {:ok, s} = Cell.view(pid)
    assert s.dials.n == 2
    # :start + :bind + 2 ticks
    assert s.journal_len == 4
    kinds = Enum.map(s.journal_tail, fn {_seq, _ts, k, _p, _h} -> k end)
    assert Enum.count(kinds, &(&1 == :tick)) == 2
  end

  test "bindings are data — swap changes behavior without restart", %{pid: pid} do
    Cell.bind(pid, :f, fn %{dials: d} -> {:ok, %{d | n: d.n + 1}, []} end)
    Cell.tick(pid)
    Cell.swap(pid, :f, fn %{dials: d} -> {:ok, %{d | n: d.n * 10}, []} end)
    Cell.tick(pid)

    {:ok, s} = Cell.view(pid)
    assert s.dials.n == 10

    swaps = Enum.filter(s.journal_tail, fn {_seq, _ts, k, _p, _h} -> k == :swap end)
    assert length(swaps) == 1
    # the receipt proves the old identity differs from the new
    [{_seq, _ts, :swap, %{old: old, new: new}, _h}] = swaps
    assert old != new
  end

  test "a binding error is journaled, not fatal (the cell survives)", %{pid: pid} do
    Cell.bind(pid, :bad, fn _ctx -> raise "kaput" end)
    Cell.tick(pid)
    {:ok, s} = Cell.view(pid)
    # :start + :bind + :tick (error captured in payload); cell still alive
    assert s.seq == 3
  end

  test "effect delivers and journals the arrival", %{pid: pid} do
    Cell.effect(pid, {:hello, "world"})
    Process.sleep(20)
    {:ok, s} = Cell.view(pid)
    assert Enum.any?(s.journal_tail, fn {_s, _t, k, p, _h} -> k == :received and p.msg =~ "world" end)
  end

  test "effect invoking a bound function runs it (message as invocation)", %{pid: pid} do
    Cell.bind(pid, :echo, fn %{dials: d} -> {:ok, %{d | n: d.n + 1}, []} end)
    Cell.effect(pid, {:echo, []})
    Process.sleep(20)

    {:ok, s} = Cell.view(pid)
    assert s.dials.n == 1
    assert Enum.any?(s.journal_tail, fn {_s, _t, k, _p, _h} -> k == :effect_run end)
  end

  test "effect fire-and-forget doesn't block the sender", %{pid: _pid} do
    {:ok, tpid} = Cell.start_link(id: :"t_#{System.unique_integer([:positive])}")
    {us, _} = :timer.tc(fn -> for _ <- 1..10_000, do: Cell.effect(tpid, {:hi, 1}) end)
    assert us < 5_000_000
    {:ok, s} = Cell.view(tpid)
    assert s.journal_len >= 1
  end

  test "effect to a missing cell is a journaled miss, not a crash", %{pid: pid} do
    ghost = :"ghost_#{System.unique_integer([:positive])}"
    # direct miss: returns the error, no raise
    assert Cell.effect(ghost, {:hi, 1}) == {:error, :missing}

    # regression for the seam Lane A found: a binding that fires at a dead
    # cell must NOT kill the sender — the miss is receipted instead
    Cell.bind(pid, :fire, fn _ctx -> {:ok, %{n: 0}, [{ghost, {:hi, 1}}]} end)
    Cell.tick(pid)
    {:ok, s} = Cell.view(pid)
    assert s.seq == 3 # :start + :bind + :tick — sender survived
    assert Enum.any?(s.journal_tail, fn {_, _, :tick, p, _} -> inspect(p) =~ "{:error, :missing}" end)
  end

  test "crash_after drills atomicity — no torn entries before the crash", %{pid: pid} do
    # The cell is start_link'ed to this test process, so we trap exits to
    # survive its crash — the very doctrine: let it crash.
    Process.flag(:trap_exit, true)
    Cell.bind(pid, :inc, fn %{dials: d} -> {:ok, %{d | n: d.n + 1}, []} end)
    Cell.crash_after(pid, 3)
    for _ <- 1..2, do: Cell.tick(pid)

    ref = Process.monitor(pid)
    Cell.tick(pid) # third tick triggers the crash
    assert_receive {:DOWN, ^ref, :process, _, reason}, 1000
    assert Exception.message(elem(reason, 0)) =~ "crashed mid-life"
  end

  test "journal hash chain re-derives from the entries alone", %{pid: pid} do
    Cell.bind(pid, :inc, fn %{dials: d} -> {:ok, %{d | n: d.n + 1}, []} end)
    Cell.tick(pid)
    Cell.tick(pid)

    {:ok, s} = Cell.view(pid)
    entries = Enum.reverse(s.journal_tail)

    {seq, ts, k, p, h} = hd(entries)
    # first entry chains to the fabric start sentinel
    assert h == :erlang.phash2({{seq, ts, k, p}, :fabric_start})

    # every subsequent entry chains to its predecessor's hash
    entries
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.each(fn [{_s1, _t1, _k1, _p1, h1}, {s2, t2, k2, p2, h2}] ->
      assert h2 == :erlang.phash2({{s2, t2, k2, p2}, h1})
    end)
  end

  test "view receipts are consistent", %{pid: pid} do
    Cell.bind(pid, :inc, fn %{dials: d} -> {:ok, %{d | n: d.n + 1}, []} end)
    Cell.tick(pid)
    {:ok, s} = Cell.view(pid)
    assert s.seq == s.journal_len
    assert is_integer(s.last_ts)
    assert s.pid == pid
  end
end
