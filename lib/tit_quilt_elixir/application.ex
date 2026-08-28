defmodule TitQuiltElixir.Application do
  @moduledoc false
  use Application

  @impl true
  def start(_type, _args) do
    children = [
      {Registry, keys: :unique, name: TitQuiltElixir.Registry},
      TitQuiltElixir.Witness
    ]

    opts = [strategy: :one_for_one, name: TitQuiltElixir.Supervisor]
    Supervisor.start_link(children, opts)
  end
end
