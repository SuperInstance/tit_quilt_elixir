defmodule TitQuiltElixir.PersistenceTest do
  use ExUnit.Case
  alias TitQuiltElixir.Persistence

  setup do
    # Clean up persistence files before each test
    on_exit(fn ->
      cleanup_persistence_files()
    end)

    {:ok, %{}}
  end

  describe "open/1" do
    test "opens a dets table for a cell_id" do
      cell_id = :test_cell_1
      {:ok, table} = Persistence.open(cell_id)
      assert is_atom(table)
      :dets.close(table)
    end

    test "is idempotent — multiple opens return same table" do
      cell_id = :test_cell_2
      {:ok, table1} = Persistence.open(cell_id)
      {:ok, table2} = Persistence.open(cell_id)
      assert table1 == table2
      :dets.close(table1)
    end

    test "different cell_ids get different tables" do
      {:ok, table1} = Persistence.open(:cell_a)
      {:ok, table2} = Persistence.open(:cell_b)
      assert table1 != table2
      :dets.close(table1)
      :dets.close(table2)
    end
  end

  describe "write/3" do
    test "writes an entry to dets" do
      cell_id = :writer_cell
      {:ok, table} = Persistence.open(cell_id)

      entry = {1, 1000, :start, %{pid: "test"}, 12345}
      Persistence.write(table, cell_id, entry)

      # Verify it's in dets
      [{_, stored}] = :dets.lookup(table, {cell_id, 1})
      assert stored == entry

      :dets.close(table)
    end

    test "writes multiple entries in sequence" do
      cell_id = :multi_cell
      {:ok, table} = Persistence.open(cell_id)

      entries = [
        {1, 1000, :start, %{pid: "test"}, 111},
        {2, 1001, :bind, %{name: :foo, arity: 1}, 222},
        {3, 1002, :tick, %{}, 333}
      ]

      Enum.each(entries, &Persistence.write(table, cell_id, &1))

      # Verify all are stored
      assert length(:dets.match_object(table, {{cell_id, :_}, :_})) == 3

      :dets.close(table)
    end
  end

  describe "read_before/2" do
    test "reads entries with seq < boundary" do
      cell_id = :reader_cell
      {:ok, table} = Persistence.open(cell_id)

      entries = [
        {1, 1000, :start, %{pid: "test"}, 111},
        {2, 1001, :bind, %{name: :a}, 222},
        {3, 1002, :bind, %{name: :b}, 333}
      ]

      Enum.each(entries, &Persistence.write(table, cell_id, &1))

      # Read entries before seq 3 (should get 1, 2)
      read = Persistence.read_before(table, cell_id, 3)
      assert length(read) == 2
      assert Enum.at(read, 0) == {1, 1000, :start, %{pid: "test"}, 111}
      assert Enum.at(read, 1) == {2, 1001, :bind, %{name: :a}, 222}

      :dets.close(table)
    end

    test "returns empty list if boundary is 1 (no entries before)" do
      cell_id = :empty_boundary_cell
      {:ok, table} = Persistence.open(cell_id)

      Persistence.write(table, cell_id, {1, 1000, :start, %{}, 111})

      read = Persistence.read_before(table, cell_id, 1)
      assert read == []

      :dets.close(table)
    end

    test "returns entries in oldest-first order (sorted by seq ascending)" do
      cell_id = :order_cell
      {:ok, table} = Persistence.open(cell_id)

      # Write in non-sequential order to test sorting
      Persistence.write(table, cell_id, {3, 1003, :tick, %{}, 333})
      Persistence.write(table, cell_id, {1, 1001, :start, %{}, 111})
      Persistence.write(table, cell_id, {2, 1002, :bind, %{}, 222})

      read = Persistence.read_before(table, cell_id, 4)
      seqs = Enum.map(read, &elem(&1, 0))
      assert seqs == [1, 2, 3]

      :dets.close(table)
    end

    test "handles different cell_ids independently" do
      {:ok, table_a} = Persistence.open(:cell_a)
      {:ok, table_b} = Persistence.open(:cell_b)

      Persistence.write(table_a, :cell_a, {1, 1000, :start, %{}, 111})
      Persistence.write(table_b, :cell_b, {1, 1000, :start, %{}, 222})
      Persistence.write(table_b, :cell_b, {2, 1001, :bind, %{}, 333})

      read_a = Persistence.read_before(table_a, :cell_a, 3)
      read_b = Persistence.read_before(table_b, :cell_b, 3)

      assert length(read_a) == 1
      assert length(read_b) == 2

      :dets.close(table_a)
      :dets.close(table_b)
    end

    test "handles closed table gracefully" do
      {:ok, table} = Persistence.open(:closed_cell)
      Persistence.write(table, :closed_cell, {1, 1000, :start, %{}, 111})
      :dets.close(table)

      # Read from closed table returns empty list (safely caught)
      read = Persistence.read_before(table, :closed_cell, 3)
      assert read == []
    end
  end

  describe "close/1" do
    test "closes a dets table" do
      {:ok, table} = Persistence.open(:close_test)
      Persistence.write(table, :close_test, {1, 1000, :start, %{}, 111})

      # Closing should work
      result = Persistence.close(table)
      assert result == :ok
    end
  end

  describe "integration: full lifecycle" do
    test "write, close, reopen, read" do
      cell_id = :lifecycle_cell
      {:ok, table1} = Persistence.open(cell_id)

      entries = [
        {1, 1000, :start, %{pid: "test"}, 111},
        {2, 1001, :tick, %{dials: %{}}, 222},
        {3, 1002, :tick, %{dials: %{x: 1}}, 333}
      ]

      Enum.each(entries, &Persistence.write(table1, cell_id, &1))
      Persistence.close(table1)

      # Reopen and verify data persisted
      {:ok, table2} = Persistence.open(cell_id)
      read = Persistence.read_before(table2, cell_id, 4)
      assert length(read) == 3
      assert Enum.at(read, 0) == Enum.at(entries, 0)
      assert Enum.at(read, 2) == Enum.at(entries, 2)

      Persistence.close(table2)
    end

    test "stress: many entries" do
      cell_id = :stress_cell
      {:ok, table} = Persistence.open(cell_id)

      # Write 1000 entries
      Enum.each(1..1000, fn seq ->
        entry = {seq, 1000 + seq, :tick, %{n: seq}, seq}
        Persistence.write(table, cell_id, entry)
      end)

      # Read half
      read = Persistence.read_before(table, cell_id, 501)
      assert length(read) == 500

      # Verify ordering
      seqs = Enum.map(read, &elem(&1, 0))
      assert seqs == Enum.to_list(1..500)

      :dets.close(table)
    end
  end

  # Helpers

  defp cleanup_persistence_files do
    persist_dir = Path.join([File.cwd!(), "persistence"])

    if File.exists?(persist_dir) do
      File.rm_rf!(persist_dir)
    end
  end
end
