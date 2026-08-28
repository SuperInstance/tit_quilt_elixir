# exp1 — spawn storm
#
# What it costs BEAM to bring up N supervised, journaled cells
# (10k / 50k / 100k). Every cell journals exactly one hash-chained
# :start entry — that cost is inside the numbers on purpose: the
# receipt ships with the cell.

defmodule Exp1 do
  @batches [10_000, 50_000, 100_000]

  def run do
    uniq = System.unique_integer([:positive])

    IO.puts("== exp1: spawn storm — fleet startup ==")
    IO.puts("BEAM: schedulers=#{:erlang.system_info(:schedulers_online)} process_limit=#{:erlang.system_info(:process_limit)}")
    IO.puts("")

    rows =
      for {n, bi} <- Enum.with_index(@batches) do
        sup = :"exp1_sup_#{uniq}_#{bi}"
        ids = Enum.map(1..n, &:"e1_#{uniq}_#{bi}_#{&1}")

        :erlang.garbage_collect()
        mem0 = :erlang.memory(:total)
        t0 = System.monotonic_time(:microsecond)
        {:ok, _} = TitQuiltElixir.start_fleet(ids, name: sup)
        t1 = System.monotonic_time(:microsecond)
        mem1 = :erlang.memory(:total)

        cc = Supervisor.count_children(sup)
        if cc.active != n, do: IO.puts("  WARN: active=#{cc.active} expected=#{n}")

        Supervisor.stop(sup)
        wait_registry_empty()
        :erlang.garbage_collect()
        mem2 = :erlang.memory(:total)

        {n, (t1 - t0) / 1000, mem1 - mem0, div(mem1 - mem0, n), mem2 - mem0}
      end

    IO.puts(
      String.pad_trailing("cells", 10) <>
        String.pad_trailing("wall_ms", 12) <>
        String.pad_trailing("mem_mb", 10) <>
        String.pad_trailing("B/cell", 10) <> "residual_mb"
    )

    Enum.each(rows, fn {n, ms, bytes, per, resid} ->
      IO.puts(
        String.pad_trailing(Integer.to_string(n), 10) <>
          String.pad_trailing(f(ms, 1), 12) <>
          String.pad_trailing(f(bytes / 1_048_576, 1), 10) <>
          String.pad_trailing(Integer.to_string(per), 10) <>
          f(resid / 1_048_576, 1)
      )
    end)

    IO.puts("")
    IO.puts("mem_mb      = :erlang.memory(:total) delta, fleet live")
    IO.puts("B/cell      = process + journal(1 :start entry) + registry entry")
    IO.puts("residual_mb = delta after Supervisor.stop + full GC (atoms/code persist)")
  end

  defp f(x, dec), do: :erlang.float_to_binary(x * 1.0, decimals: dec)

  defp wait_registry_empty do
    deadline = System.monotonic_time(:millisecond) + 20_000
    spin_registry(deadline)
  end

  defp spin_registry(deadline) do
    if Registry.count(TitQuiltElixir.Registry) == 0 or
         System.monotonic_time(:millisecond) > deadline do
      :ok
    else
      spin_registry(deadline)
    end
  end
end

Exp1.run()
