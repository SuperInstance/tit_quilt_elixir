# exp2 — effect throughput
#
# Two measures of the EFFECT opcode (send/2), end to end. Every hop is
# a message send + a journaled :effect_run + a journaled run entry +
# phash2 chaining — the receipt rides along on every single hop.
#
#   1. ping-pong rally — two cells volley a counter via bound functions
#      that RETURN effects; arrival of a message naming a bound function
#      invokes it. Cap = 10_000 runs per cell.
#   2. ring — 100 cells each forward to the next; 100 laps = 10_000 hops.
#
# Done-detection is itself an effect sent back to this script process,
# so no polling touches the cells mid-flight.

defmodule Exp2 do
  @cap 10_000
  @ring 100
  @laps 100

  def run do
    uniq = System.unique_integer([:positive])
    parent = self()
    IO.puts("== exp2: effect throughput ==")

    # ---- 1. ping-pong rally ------------------------------------------
    a = :"pp_#{uniq}_a"
    b = :"pp_#{uniq}_b"
    {:ok, _} = TitQuiltElixir.start_fleet([a, b], name: :"exp2_pp_#{uniq}")

    # a binds :ping (fires {:pong, n} at b); b binds :pong (fires {:ping, n} at a).
    TitQuiltElixir.bind(a, :ping, fn %{dials: d} ->
      n = Map.get(d, :n, 0) + 1

      if n >= @cap do
        {:ok, %{n: n}, [{parent, {:rally_done, n}}]}
      else
        {:ok, %{n: n}, [{b, {:pong, n}}]}
      end
    end)

    TitQuiltElixir.bind(b, :pong, fn %{dials: d} ->
      n = Map.get(d, :n, 0) + 1

      if n >= @cap do
        {:ok, %{n: n}, [{parent, {:rally_done, n}}]}
      else
        {:ok, %{n: n}, [{a, {:ping, n}}]}
      end
    end)

    t0 = System.monotonic_time(:microsecond)
    TitQuiltElixir.tick(a)

    receive do
      {:effect, _from, {:rally_done, _n}} -> :ok
    after
      30_000 -> raise "rally timeout"
    end

    t1 = System.monotonic_time(:microsecond)
    {:ok, va} = TitQuiltElixir.view(a)
    {:ok, vb} = TitQuiltElixir.view(b)
    msgs = count_runs(va) + count_runs(vb)
    us = t1 - t0

    IO.puts("")
    IO.puts("ping-pong rally (2 cells; hop = send + 2 journal entries + phash2):")
    IO.puts("  a_runs=#{va.dials.n}  b_runs=#{vb.dials.n}  round_trips=#{vb.dials.n}")
    IO.puts("  messages=#{msgs}  wall_ms=#{f(us / 1000, 2)}")
    IO.puts("  msgs/sec=#{f(msgs / (us / 1_000_000), 0)}  us/msg=#{f(us / msgs, 2)}")

    # ---- 2. 100-cell ring, 100 laps ----------------------------------
    ring_ids = Enum.map(0..(@ring - 1), &:"rg_#{uniq}_#{&1}")
    {:ok, _} = TitQuiltElixir.start_fleet(ring_ids, name: :"exp2_ring_#{uniq}")
    arr = List.to_tuple(ring_ids)

    ring_ids
    |> Enum.with_index()
    |> Enum.each(fn {id, i} ->
      next = elem(arr, rem(i + 1, @ring))

      # cell 0 stops forwarding after lap 100 and reports to the parent.
      TitQuiltElixir.bind(id, :pass, fn %{dials: d} ->
        runs = Map.get(d, :runs, 0) + 1

        if i == 0 and runs > @laps do
          {:ok, %{runs: runs}, [{parent, {:ring_done, runs - 1}}]}
        else
          {:ok, %{runs: runs}, [{next, {:pass, 0}}]}
        end
      end)
    end)

    t2 = System.monotonic_time(:microsecond)
    TitQuiltElixir.tick(elem(arr, 0))

    laps_done =
      receive do
        {:effect, _from, {:ring_done, laps}} -> laps
      after
        30_000 -> raise "ring timeout"
      end

    t3 = System.monotonic_time(:microsecond)
    hops = laps_done * @ring
    us2 = t3 - t2

    IO.puts("")
    IO.puts("ring (100 cells, 100 laps through the registry by id):")
    IO.puts("  laps=#{laps_done}  hops=#{hops}  wall_ms=#{f(us2 / 1000, 2)}")
    IO.puts("  hops/sec=#{f(hops / (us2 / 1_000_000), 0)}  us/hop=#{f(us2 / hops, 2)}")
  end

  defp count_runs(view) do
    Enum.count(view.journal, fn {_s, _t, k, _p, _h} -> k == :effect_run end)
  end

  defp f(x, dec), do: :erlang.float_to_binary(x * 1.0, decimals: dec)
end

Exp2.run()
