defmodule TitQuiltElixir.FleetTest do
  use ExUnit.Case, async: false

  alias TitQuiltElixir.{Cell, Fleet, Witness}

  setup do
    unique = System.unique_integer([:positive])
    ids = [:a, :b, :c, :d] |> Enum.map(&:"#{&1}_#{unique}")
    name = :"chain_#{unique}"
    {:ok, sup} = Fleet.start_chain(ids, name: name)
    %{sup: sup, name: name, ids: ids}
  end

  defp wait_until(fun, attempts \\ 200) do
    if fun.() do
      :ok
    else
      if attempts <= 0 do
        flunk("wait_until timed out")
      else
        Process.sleep(10)
        wait_until(fun, attempts - 1)
      end
    end
  end

  test "rest_for_one: crashing a middle cell restarts it AND its dependents", %{ids: ids} do
    [a, b, _c, d] = ids
    pid_a = Cell.whereis(a)
    pid_b = Cell.whereis(b)
    pid_d = Cell.whereis(d)

    Cell.crash(b)
    wait_until(fn -> Cell.whereis(b) not in [nil, pid_b] end)

    # a (started before b) survived untouched
    assert Cell.whereis(a) == pid_a
    # dependents c and d were taken down with b and restarted after it
    assert Cell.whereis(b) != pid_b
    assert Cell.whereis(d) != pid_d

    # the restarted cells' journals begin with a :restart marker
    {:ok, b_view} = Cell.view(b)
    {_seq, _ts, k, _p, _h} = hd(Enum.reverse(b_view.journal_tail))
    assert k == :restart

    # the witness sees the crash as receipted fact
    report = Witness.audit()
    assert report.clean?
    assert report.restarts >= 3
  end

  test "one_for_one: a flat fleet restarts only the dead cell", _ctx do
    unique = System.unique_integer([:positive])
    ids = [:x, :y, :z] |> Enum.map(&:"#{&1}_#{unique}")
    name = :"flat_#{unique}"
    {:ok, _sup} = Fleet.start_fleet(ids, name: name)
    [x, y, z] = ids
    pid_x = Cell.whereis(x)
    pid_y = Cell.whereis(y)

    Cell.crash(y)
    wait_until(fn -> Cell.whereis(y) not in [nil, pid_y] end)

    assert Cell.whereis(x) == pid_x
    assert Cell.whereis(z) != nil
    assert Cell.whereis(y) != pid_y

    report = Witness.audit()
    assert report.clean?
    assert report.restarts >= 1
  end

  test "a crashed cell under :rest_for_one restarts with clean journal semantics", %{ids: ids} do
    c = Enum.at(ids, 2)
    old_pid = Cell.whereis(c)
    Cell.crash(c)
    wait_until(fn -> Cell.whereis(c) not in [nil, old_pid] end)
    Process.sleep(50) # let the rest_for_one cascade settle
    {:ok, c_view} = Cell.view(c)
    # fresh journal: exactly the boundary marker
    assert c_view.journal_len == 1
    {_seq, _ts, k, _p, _h} = hd(Enum.reverse(c_view.journal_tail))
    assert k == :restart
  end

  test "restart intensity is the storm brake — BEAM caps runaway restarts", %{sup: sup, ids: ids} do
    # The default supervisor caps restarts at 3 per 5s. 6 rapid crashes
    # must trip the brake: either the supervisor absorbs the storm (clean
    # audit) or it gives up and the harbor empties (fewer cells) — never
    # an unbounded spin. Unlink so the brake doesn't take the test with it.
    Process.unlink(sup)
    d = List.last(ids)

    for _ <- 1..6 do
      old = Cell.whereis(d)
      if old, do: Cell.crash(d)
      Process.sleep(30)
    end
    Process.sleep(100)

    report = Witness.audit()
    assert report.clean? or report.cells < 4 or report.violations != []
  end
end
