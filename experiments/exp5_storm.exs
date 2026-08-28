# exp5 — chaos storm
#
# 100 cells, each with 2 bindings (:increment — pure dial bump;
# :zap — probabilistic effect to a random peer, which if it names a
# bound function invokes that peer's bindings: a damped chain reaction,
# expected effects per run = 0.5 < 1, so it dies out on its own).
#
# 5_000 random ops (tick / effect / bind / swap) spread across the whole
# storm, plus 10 cells crashed mid-storm. First run found a real seam in
# the fabric (kept as a finding, not patched in the lib): firing an
# effect at a cell mid-restart raises in Cell.effect/2 (name resolution
# via Registry), and the raise lands in run/2 — killing the SENDER. That
# bonus restart plus tight crash pacing tripped the supervisor's default
# restart intensity (3-in-5s) — the storm brake — and the fleet correctly
# shut down. Kernel behavior: right. Experiment budgeting: wrong. So
# here: zaps never target the 10 crash victims, and crashes are paced
# 2.5s apart with headroom under the intensity budget.
# Witness.audit at the end must be clean.

defmodule Exp5 do
  @cells 100
  @ops 5_000
  @crashes 10
  @crash_spacing_ms 2_500

  def run do
    uniq = System.unique_integer([:positive])
    ids = Enum.map(1..@cells, &:"st_#{uniq}_#{&1}")
    {:ok, _} = TitQuiltElixir.start_fleet(ids, name: :"exp5_#{uniq}")

    victims = Enum.take_random(ids, @crashes)
    # zaps never target victims — a mid-restart name is a raise in the
    # fabric's effect path (see header). This storm tests the supervisor,
    # not that seam twice.
    peers = ids -- victims

    Enum.each(ids, fn id ->
      TitQuiltElixir.bind(id, :increment, fn %{dials: d} ->
        {:ok, Map.update(d, :inc, 1, &(&1 + 1))}
      end)

      TitQuiltElixir.bind(id, :zap, fn %{dials: d} ->
        d = Map.update(d, :zap, 1, &(&1 + 1))

        if :rand.uniform() < 0.5 do
          {:ok, d, [{Enum.random(peers), {:increment, []}}]}
        else
          {:ok, d}
        end
      end)
    end)

    t0 = System.monotonic_time(:millisecond)

    # ---- storm: 5_000 ops spread over ~23s, crashes paced by clock ----
    {skipped, crashes_done} =
      Enum.reduce(1..@ops, {0, 0}, fn i, {sk, cd} ->
        cd = maybe_crash(victims, cd, t0)
        if rem(i, 10) == 0, do: Process.sleep(45)

        case safe_op(ids) do
          :ok -> {sk, cd}
          :skip -> {sk + 1, cd}
        end
      end)

    # ---- drain any remaining crashes still on the schedule -----------
    crashes_done = drain_crashes(victims, crashes_done, t0)

    # let in-flight cascades land before auditing
    Process.sleep(100)

    audit =
      case TitQuiltElixir.audit() do
        %{clean?: true} = a -> a
        _not_clean ->
          Process.sleep(50)
          TitQuiltElixir.audit()
      end

    storm_ms = System.monotonic_time(:millisecond) - t0
    inc_total = dial_sum(ids, :inc)
    zap_total = dial_sum(ids, :zap)
    ticks_total = journal_sum(ids, :tick)

    IO.puts("== exp5: chaos storm ==")
    IO.puts("")
    IO.puts("cells=#{@cells} ops=#{@ops} crashes=#{crashes_done} skipped_ops=#{skipped}")
    IO.puts("crash pacing=#{@crash_spacing_ms}ms (headroom under supervisor intensity 3-in-5s)")
    IO.puts("storm wall_ms=#{storm_ms}")
    IO.puts("increment invocations (dials :inc total)=#{inc_total}")
    IO.puts("zap bindings run (dials :zap total)=#{zap_total}")
    IO.puts("ticks journaled=#{ticks_total}")
    IO.puts("")
    IO.puts("Witness.audit() full report:")
    IO.inspect(audit, label: "")
    IO.puts("")
    IO.puts("clean?=#{audit.clean?} restarts=#{audit.restarts} (expect #{@crashes}) cells=#{audit.cells} (expect #{@cells})")

    if not audit.clean? or audit.restarts != @crashes or audit.cells != @cells do
      IO.puts("  UNEXPECTED RESULT — see report above")
    end
  end

  defp maybe_crash(victims, cd, t0) do
    now = System.monotonic_time(:millisecond) - t0

    if cd < length(victims) and now >= cd * @crash_spacing_ms do
      TitQuiltElixir.crash(Enum.at(victims, cd))
      cd + 1
    else
      cd
    end
  end

  defp drain_crashes(victims, cd, t0) do
    if cd >= length(victims) do
      cd
    else
      now = System.monotonic_time(:millisecond) - t0
      wait = cd * @crash_spacing_ms - now
      if wait > 0, do: Process.sleep(wait)

      TitQuiltElixir.crash(Enum.at(victims, cd))
      drain_crashes(victims, cd + 1, t0)
    end
  end

  defp safe_op(ids) do
    id = Enum.random(ids)

    try do
      case :rand.uniform(100) do
        r when r <= 40 ->
          TitQuiltElixir.tick(id)

        r when r <= 60 ->
          TitQuiltElixir.effect(id, {:increment, []})

        r when r <= 70 ->
          TitQuiltElixir.effect(id, {:noise, :rand.uniform(100)})

        r when r <= 85 ->
          TitQuiltElixir.bind(id, :"extra_#{:rand.uniform(3)}", fn %{dials: d} ->
            {:ok, Map.update(d, :e, 1, &(&1 + 1))}
          end)

        _ ->
          if :rand.uniform() < 0.5 do
            TitQuiltElixir.swap(id, :increment, fn %{dials: d} ->
              {:ok, Map.update(d, :inc, 1, &(&1 + 2))}
            end)
          else
            TitQuiltElixir.swap(id, :increment, fn %{dials: d} ->
              {:ok, Map.update(d, :inc, 1, &(&1 + 3))}
            end)
          end
      end

      :ok
    rescue
      _ -> :skip
    catch
      :exit, _ -> :skip
    end
  end

  defp dial_sum(ids, key) do
    Enum.reduce(ids, 0, fn id, acc ->
      try do
        case TitQuiltElixir.view(id) do
          {:ok, v} -> acc + Map.get(v.dials, key, 0)
          _ -> acc
        end
      rescue
        _ -> acc
      catch
        :exit, _ -> acc
      end
    end)
  end

  defp journal_sum(ids, kind) do
    Enum.reduce(ids, 0, fn id, acc ->
      try do
        case TitQuiltElixir.view(id) do
          {:ok, v} -> acc + Enum.count(v.journal, fn {_s, _t, k, _p, _h} -> k == kind end)
          _ -> acc
        end
      rescue
        _ -> acc
      catch
        :exit, _ -> acc
      end
    end)
  end
end

Exp5.run()
