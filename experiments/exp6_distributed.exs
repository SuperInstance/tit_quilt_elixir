# EXP-6: DISTRIBUTED — the fleet across BEAM nodes
#
# Question: what does BEAM distribution give the fabric for free, and what
# does it NOT give?
#
# Honest note up front: the original plan said to Node.start(:"a@127.0.0.1")
# AND Node.start(:"b@127.0.0.1") in this one VM. That is impossible — one VM
# hosts exactly one node; the second call returns
# {:error, {:already_started, pid}} (verified below in section 1). The real
# one-machine distributed test is two OS processes: node a is THIS VM
# (named below), node b is a second BEAM we spawn from here. Isolated
# process spaces, isolated supervision trees, isolated Registries — that is
# what distribution actually means.

a_node = :"a@127.0.0.1"
b_node = :"b@127.0.0.1"

say = fn s -> IO.puts("\n=== [#{s}]") end
view_b = fn -> :rpc.call(b_node, TitQuiltElixir.Cell, :view, [:remote_cell]) |> elem(1) end

# wait_until: poll fn until truthy or timeout (ms); returns value or raises
wait_until = fn f, timeout ->
  deadline = System.monotonic_time(:millisecond) + timeout
  Stream.repeatedly(fn ->
    if System.monotonic_time(:millisecond) > deadline, do: throw(:timeout)
    case f.() do
      nil -> (Process.sleep(100); nil)
      v -> v
    end
  end) |> Enum.find(& &1)
end

# ---------------------------------------------------------------- [0] epmd
say.("0 epmd")
System.cmd("epmd", ["-daemon"], stderr_to_stdout: true)
IO.puts("epmd reachable: #{inspect(:erl_epmd.names() != {:error, :address})}")

# ------------------------------------------------- [1] the literal spec attempt
say.("1 Node.start on ONE VM — the honest negative")
{:ok, _} = Node.start(a_node)
second = Node.start(b_node)
IO.puts("first  Node.start(#{a_node}) -> :ok (this VM is node a)")
IO.puts("second Node.start(#{b_node}) -> #{inspect(second)}")
IO.puts("FINDING: one VM hosts one node. 'Two nodes, one VM' is not a thing;")
IO.puts("the standard one-machine distributed test is TWO VMs. Spawning node b.")

# ------------------------------------------------------ [2] spawn node b, connect
say.("2 spawn node b (second BEAM OS process), connect both ways")
b_log = "/tmp/tqe_node_b.log"
# erl's wrapper derives ROOTDIR via readlink of $0; the VM also rewrites its
# own PATH to put the (unpatched, Debian-hardcoded) erts-bin copy first —
# so spawn b with the patched beams usr/bin pinned to the FRONT of PATH.
beams = Path.expand("~/.local/opt/beams")
cmd = "PATH=#{beams}/usr/bin:$PATH #{beams}/usr/bin/elixir --name #{b_node} -S mix run --no-compile --no-deps-check --no-halt > #{b_log} 2>&1 &"
System.cmd("sh", ["-c", cmd])

connected =
  try do
    wait_until.(fn ->
      if Node.connect(b_node) and b_node in Node.list(), do: :ok
    end, 30_000)
  catch
    :timeout -> raise("could not connect to #{b_node}; see #{b_log}")
  end
_ = connected  # (the wait itself is the point; symmetric proof below)

# The act of connecting is symmetric: b appears in a's list and vice versa.
IO.puts("a sees nodes: #{inspect(Node.list())}")
IO.puts("b sees nodes: #{inspect(:rpc.call(b_node, Node, :list, []))}")
IO.puts("connected both ways: #{inspect(b_node in Node.list() and a_node in :rpc.call(b_node, Node, :list, []))}")

# ------------------------------------------------------------- [3] apps per node
say.("3 app per node (b gets its OWN Registry + Witness)")
# FINDING: Node.connect succeeds the moment b's VM boots — seconds BEFORE
# `mix run` has loaded the project. Connection != readiness; await the app.
try do
  wait_until.(fn ->
    apps = :rpc.call(b_node, :application, :which_applications, [])
    if is_list(apps) and List.keymember?(apps, :tit_quilt_elixir, 0), do: :ok
  end, 30_000)
catch
  :timeout -> raise("app never started on #{b_node}; see #{b_log}")
end
{:ok, _} = :rpc.call(b_node, Application, :ensure_all_started, [:tit_quilt_elixir])
{:ok, _} = Application.ensure_all_started(:tit_quilt_elixir)
a_reg = :erlang.whereis(TitQuiltElixir.Registry)
b_reg = :rpc.call(b_node, :erlang, :whereis, [TitQuiltElixir.Registry])
IO.puts("node a app running (mix run); node b app ensured via rpc — each started its own")
IO.puts("Registry on a: #{inspect(a_reg)}   Registry on b: #{inspect(b_reg)}")
IO.puts("each Registry lives on its own node: #{inspect(:erlang.node(a_reg) == a_node and :erlang.node(b_reg) == b_node)}")

# ------------------------------------------------------------------ [4] spawn cells
say.("4 a cell on each node")
unique = System.unique_integer([:positive])
{:ok, _} = TitQuiltElixir.start_chain([:local_cell], name: :"a_chain_#{unique}")

# FINDING (paid for, twice): (1) a supervisor started via plain rpc is
# linked to the TRANSIENT rpc process — the tree dies when the rpc returns;
# (2) a closure defined in this script cannot be spawned on b — its module
# doesn't exist there. The cure: a real module present on both nodes, whose
# process starts the chain and stays alive (TitQuiltElixir.Tender).
tender = Node.spawn(b_node, TitQuiltElixir.Tender, :own_chain, [[:remote_cell], [name: :"b_chain_#{unique}"]])
remote_pid = wait_until.(fn -> :rpc.call(b_node, TitQuiltElixir.Cell, :whereis, [:remote_cell]) end, 5_000)

local_pid = TitQuiltElixir.Cell.whereis(:local_cell)
IO.puts("tender on b: #{inspect(tender)} — the persistent owner of b's chain")
IO.puts("local_cell  on #{inspect(:erlang.node(local_pid))}: #{inspect(local_pid)}")
IO.puts("remote_cell on #{inspect(:erlang.node(remote_pid))}: #{inspect(remote_pid)}")

# Local Registry cannot see b's names — namespaces are per-node too.
IO.puts("a's Registry.lookup(:remote_cell) -> #{inspect(Registry.lookup(TitQuiltElixir.Registry, :remote_cell))} (b's names are not here)")

# ------------------------------------------------------- [5] cross-node effect
say.("5 cross-node effect: a sends, b's journal receives")
:ok = TitQuiltElixir.Cell.effect(remote_pid, {:ping, 1})

# effects are fire-and-forget; wait for b's journal to grow by 1
v = wait_until.(fn -> if view_b.().journal_len >= 2, do: view_b.() end, 5_000)
{_, _, kind, payload, _} = hd(v.journal)
IO.puts("b journal_len: #{v.journal_len}; newest entry kind: #{inspect(kind)}")
IO.puts("  from: #{inspect(payload.from)}  msg: #{inspect(payload.msg)}")
# a pid rendered on b as <0.x.y> is LOCAL to b; anything else crossed the wire
crossed = kind == :received and payload.msg == inspect({:ping, 1}) and
          not String.contains?(payload.from, "<0.")
IO.puts("  sender pid is foreign on b (came over the wire): #{inspect(crossed)}")

# ------------------------------------------------ [6] round-trip measurement
say.("6 throughput: 1000 cross-node effects (a's cell -> b's cell)")

# Bind one binding on a's local cell that fires a single effect at b's pid
# every run; each tick = 1 journal stamp on a + 1 cross-node send from a's
# CELL process (not the script) to b's CELL process.
:ok = TitQuiltElixir.bind(:local_cell, :echoer, fn _ctx ->
  {:ok, %{}, [{remote_pid, {:ping, :batch}}]}
end)

base_b = view_b.().journal_len
n = 1000

t0 = System.monotonic_time(:microsecond)
for _ <- 1..n, do: TitQuiltElixir.tick(:local_cell)

# wait until all n have landed on b (each lands as one :received entry)
wait_until.(fn -> if view_b.().journal_len >= base_b + n, do: :done end, 60_000)
t1 = System.monotonic_time(:microsecond)

received = view_b.().journal_len - base_b
elapsed_s = (t1 - t0) / 1_000_000
IO.puts("effects sent: #{n}, received on b: #{received} (all landed: #{inspect(received == n)})")
IO.puts("elapsed: #{Float.round(elapsed_s, 3)}s -> cross-node effects/sec: #{Float.round(n / elapsed_s, 0)}")
IO.puts("(includes a-side journal stamp per tick; the wire itself is faster)")

# rpc round-trip latency (a -> b -> a), the pure distribution-boundary cost
{rt_us, ^b_node} = :timer.tc(fn -> :rpc.call(b_node, :erlang, :node, []) end)
IO.puts("single rpc.call round-trip (a->b->a): #{rt_us} µs")
{rt_batch, _} = :timer.tc(fn -> for(_ <- 1..1000, do: :rpc.call(b_node, :erlang, :node, [])) end)
IO.puts("1000 rpc round-trips: #{Float.round(rt_batch / 1000, 1)} µs avg")

# ---------------------------------------------------------------- [7] failure drill
say.("7 failure drill: crash b's cell, b's supervisor restarts it, a untouched")
old_remote = remote_pid
:ok = :rpc.call(b_node, TitQuiltElixir.Cell, :crash, [:remote_cell])

new_remote = wait_until.(fn ->
  pid = :rpc.call(b_node, TitQuiltElixir.Cell, :whereis, [:remote_cell])
  if is_pid(pid) and pid != old_remote, do: pid
end, 5_000)

IO.puts("old pid #{inspect(old_remote)} -> new pid #{inspect(new_remote)} (restarted: #{inspect(new_remote != old_remote)})")

b_audit = :rpc.call(b_node, TitQuiltElixir.Witness, :audit, [])
a_audit = TitQuiltElixir.Witness.audit()
IO.puts("b's Witness.audit: clean? #{inspect(b_audit.clean?)}, restarts #{b_audit.restarts}, cells #{b_audit.cells}, entries #{b_audit.entries}")
IO.puts("a's Witness.audit: clean? #{inspect(a_audit.clean?)}, restarts #{a_audit.restarts}, cells #{a_audit.cells}, entries #{a_audit.entries}")
IO.puts("a's local_cell pid unchanged through b's crash: #{inspect(TitQuiltElixir.Cell.whereis(:local_cell) == local_pid)}")

# ----------------------------------------- [8] negative: supervision is PER-NODE
say.("8 negative check: supervision is PER-NODE, not cross-node")
pid_b_before = :rpc.call(b_node, TitQuiltElixir.Cell, :whereis, [:remote_cell])
b_restarts_before = :rpc.call(b_node, TitQuiltElixir.Witness, :audit, []).restarts

:ok = TitQuiltElixir.crash(:local_cell)  # crash A'S cell

local_new = wait_until.(fn ->
  pid = TitQuiltElixir.Cell.whereis(:local_cell)
  if is_pid(pid) and pid != local_pid, do: pid
end, 5_000)

Process.sleep(300) # give any hypothetical cross-node restart time to show itself
pid_b_after = :rpc.call(b_node, TitQuiltElixir.Cell, :whereis, [:remote_cell])
b_restarts_after = :rpc.call(b_node, TitQuiltElixir.Witness, :audit, []).restarts

IO.puts("a's local_cell: #{inspect(local_pid)} -> #{inspect(local_new)} (a's supervisor restarted it: #{inspect(local_new != local_pid)})")
IO.puts("b's remote_cell pid after a's crash: #{inspect(pid_b_after)} (unchanged: #{inspect(pid_b_after == pid_b_before)})")
IO.puts("b's restart count before/after a's crash: #{b_restarts_before}/#{b_restarts_after} (b never noticed: #{inspect(b_restarts_after == b_restarts_before)})")
IO.puts("FINDING: supervision is per-node. a's supervisor restarts a's children;")
IO.puts("nothing restarts across nodes automatically — cross-node liveness needs")
IO.puts("explicit links/monitors + remote restarts, built by the fleet, not OTP.")

# --------------------------------------------- [9] node loss: the other negative
say.("9 node loss: stop node b entirely; a keeps heading")
:rpc.call(b_node, :init, :stop, [])
Process.sleep(500)
IO.puts("node b gone; a still alive: #{inspect(node() == a_node)}")
final_audit = TitQuiltElixir.Witness.audit()
IO.puts("a's final Witness.audit: clean? #{inspect(final_audit.clean?)}, cells #{final_audit.cells}, restarts #{final_audit.restarts}")
IO.puts("FINDING: no failover. b's cells died with b; OTP ships no automatic")
IO.puts("migration — cross-node liveness is the fleet's job (monitors + remote start).")

IO.puts("\n=== EXP-6 DONE")
