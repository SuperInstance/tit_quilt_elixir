defmodule TitQuiltElixir.WitnessTest do
  use ExUnit.Case, async: false

  alias TitQuiltElixir.{Cell, Fleet, Witness}

  test "audit is clean on a healthy fleet under a storm" do
    unique = System.unique_integer([:positive])
    ids = for i <- 1..50, do: :"storm_#{unique}_#{i}"
    {:ok, _sup} = Fleet.start_fleet(ids, name: :"storm_fleet_#{unique}")

    # bind + tick + effect storm across the fleet
    Enum.each(ids, fn id ->
      Cell.bind(id, :inc, fn %{dials: d} -> {:ok, Map.update(d, :n, 1, &(&1 + 1)), []} end)
    end)

    for _ <- 1..100, id <- Enum.take_random(ids, 10), do: Cell.tick(id)

    report = Witness.audit()
    assert report.clean?
    assert report.cells == 50
    assert report.entries > 500
    assert report.restarts == 0
  end

  test "audit counts restarts as receipted facts" do
    unique = System.unique_integer([:positive])
    {:ok, _sup} = Fleet.start_chain([:w1, :w2], name: :"witness_chain_#{unique}")
    old_pid = Cell.whereis(:w1)
    Cell.crash(:w1)
    wait_until(fn -> Cell.whereis(:w1) not in [nil, old_pid] end)
    Process.sleep(50) # let the rest_for_one cascade settle

    report = Witness.audit()
    assert report.clean?
    assert report.restarts >= 1
  end

  test "audit catches a dead cell (process down)" do
    unique = System.unique_integer([:positive])
    {:ok, pid} = Cell.start_link(id: :"lonely_#{unique}")
    Process.unlink(pid)
    Process.exit(pid, :kill)

    wait_until(fn ->
      match?({:ok, %{clean?: false}}, {:ok, Witness.audit()}) or
        Cell.whereis(:"lonely_#{unique}") == nil
    end)

    # A standalone (unsupervised) cell stays dead — the witness sees it
    # either gone from the registry or down. Either way the fleet state
    # is not silently "clean" with a corpse in it.
    report = Witness.audit()
    assert report.cells < 1 or report.violations != [] or not report.clean?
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
end
