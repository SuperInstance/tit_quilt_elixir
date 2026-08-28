# exp3 — chain crash / :rest_for_one recovery
#
# 20 cells in a :rest_for_one chain. Crash cell 10. The supervisor
# must: kill children 11..20 (dependents of the cause), restart 10..20
# in order. We measure wall time from crash to "cell 10 has a new pid
# AND all of 11..20 have new pids", how many pids actually changed,
# whether 1..9 kept their pids, and what the Witness says.

defmodule Exp3 do
  @chain 20

  def run do
    uniq = System.unique_integer([:positive])
    IO.puts("== exp3: chain crash — :rest_for_one recovery ==")

    ids = Enum.map(1..@chain, &:"ch_#{uniq}_#{&1}")
    {:ok, _} = TitQuiltElixir.start_chain(ids, name: :"exp3_#{uniq}")

    before = Map.new(ids, &{&1, TitQuiltElixir.Cell.whereis(&1)})
    victim = Enum.at(ids, 9)
    downstream = Enum.slice(ids, 10, 10)

    t0 = System.monotonic_time(:microsecond)
    TitQuiltElixir.crash(victim)

    {t1, spins} =
      spin_until(
        fn ->
          pv = TitQuiltElixir.Cell.whereis(victim)

          pv != nil and pv != before[victim] and
            Enum.all?(downstream, fn id ->
              p = TitQuiltElixir.Cell.whereis(id)
              p != nil and p != before[id]
            end)
        end,
        5_000
      )

    after_ = Map.new(ids, &{&1, TitQuiltElixir.Cell.whereis(&1)})
    changed = Enum.count(ids, fn id -> after_[id] != before[id] end)
    upstream_untouched = Enum.all?(Enum.slice(ids, 0, 9), fn id -> after_[id] == before[id] end)

    audit = TitQuiltElixir.audit()

    IO.puts("")
    IO.puts("chain of 20 (:rest_for_one), crash cell 10:")
    IO.puts("  recovery_us=#{t1 - t0}  (#{f((t1 - t0) / 1000, 2)} ms, spin_polls=#{spins})")
    IO.puts("  pids_changed=#{changed} (expect 11: cells 10..20)")
    IO.puts("  upstream_1_to_9_untouched=#{upstream_untouched}")
    IO.puts("  witness: cells=#{audit.cells} restarts=#{audit.restarts} entries=#{audit.entries} clean?=#{audit.clean?}")
    IO.puts("  violations=#{inspect(audit.violations)}")

    if changed != 11 or audit.restarts != 11 or not audit.clean? or not upstream_untouched do
      IO.puts("  UNEXPECTED RESULT — see above")
    end
  end

  defp spin_until(fun, timeout_ms) do
    deadline = System.monotonic_time(:microsecond) + timeout_ms * 1000
    do_spin(fun, deadline, 0)
  end

  defp do_spin(fun, deadline, n) do
    cond do
      fun.() -> {System.monotonic_time(:microsecond), n}
      System.monotonic_time(:microsecond) > deadline -> raise "spin timeout"
      true -> do_spin(fun, deadline, n + 1)
    end
  end

  defp f(x, dec), do: :erlang.float_to_binary(x * 1.0, decimals: dec)
end

Exp3.run()
