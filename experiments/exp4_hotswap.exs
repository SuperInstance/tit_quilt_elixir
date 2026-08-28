# exp4 — live hot swap
#
# Bind :f as an increment, tick 3x, swap :f to multiply-by-10 while the
# cell is alive, tick 2x. The cell keeps its pid (no restart, journal
# uninterrupted) and the swap leaves a receipt in the journal proving
# which binding identity was replaced by which.
#
# Note: the two fns are distinct literals, because on OTP 27 fun
# identity is per code location (module/index/name), not per closure.

defmodule Exp4 do
  def run do
    uniq = System.unique_integer([:positive])
    id = :"hs_#{uniq}"
    {:ok, _} = TitQuiltElixir.start_cell(id: id)
    pid0 = TitQuiltElixir.Cell.whereis(id)

    TitQuiltElixir.bind(id, :f, fn %{dials: d} ->
      {:ok, Map.update(d, :x, 1, &(&1 + 1))}
    end)

    for _ <- 1..3, do: TitQuiltElixir.tick(id)
    {:ok, v1} = TitQuiltElixir.view(id)
    x1 = v1.dials.x

    TitQuiltElixir.swap(id, :f, fn %{dials: d} ->
      {:ok, Map.update(d, :x, 1, &(&1 * 10))}
    end)

    for _ <- 1..2, do: TitQuiltElixir.tick(id)
    {:ok, v2} = TitQuiltElixir.view(id)
    x2 = v2.dials.x
    pid1 = TitQuiltElixir.Cell.whereis(id)

    {seq, ts, :swap, %{name: :f, old: old_id, new: new_id}, _hash} =
      Enum.find(v2.journal, fn {_s, _t, kind, _p, _h} -> kind == :swap end)

    IO.puts("== exp4: live hot swap ==")
    IO.puts("")
    IO.puts("bind :f = x+1, tick x3            -> x=#{x1} (expect 3)")
    IO.puts("swap :f = x*10 (cell keeps living), tick x2 -> x=#{x2} (expect 300)")
    IO.puts("pid before=#{inspect(pid0)}")
    IO.puts("pid after =#{inspect(pid1)}  same_pid=#{pid0 == pid1}")
    IO.puts("journal seq continuous across swap: v1.seq=#{v1.seq} -> v2.seq=#{v2.seq}")
    IO.puts("")
    IO.puts("swap receipt (journal entry ##{seq}, ts=#{ts}):")
    IO.puts("  name=:f  old=#{inspect(old_id)}")
    IO.puts("          new=#{inspect(new_id)}")
    IO.puts("  identities_differ=#{old_id != new_id}")

    if pid0 != pid1 or old_id == new_id or x1 != 3 or x2 != 300 do
      IO.puts("  UNEXPECTED RESULT — see above")
    end
  end
end

Exp4.run()
