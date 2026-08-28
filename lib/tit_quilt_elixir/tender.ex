defmodule TitQuiltElixir.Tender do
  @moduledoc """
  The persistent owner of a remotely-started chain.

  Two distribution facts, paid for in exp6, live here:

    1. A supervisor started via `rpc` is linked to the *transient* rpc
       process — the tree dies the moment the rpc returns.
    2. Anonymous funs defined in a script cannot be spawned on a remote
       node — the defining module does not exist there.

  A tender is the cure for both: a real module (present on every node
  that loads this app) whose process starts the chain and then stays
  alive, owning it. On a boat, the tender keeps the hull while the
  crew comes and goes.
  """

  @doc """
  Start a chain (see `TitQuiltElixir.Fleet.start_chain/2`) and own it
  forever. Spawn this on the node where the chain must live:

      Node.spawn(remote_node, TitQuiltElixir.Tender, :own_chain, [ids, opts])
  """
  def own_chain(ids, opts \\ []) do
    {:ok, _} = TitQuiltElixir.start_chain(ids, opts)
    Process.sleep(:infinity)
  end
end
