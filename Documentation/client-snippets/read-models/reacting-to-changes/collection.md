```elixir
defmodule MyApp.Reactors.AccountBatchProjector do
  use Cratis.Chronicle.ReadModels.Reactor, model: MyApp.ReadModels.Account

  @impl true
  def on_modified(account, _changeset) do
    # A change carries at most one instance, not a batch from the kernel.
    account
    |> List.wrap()
    |> Enum.each(&sync/1)
  end

  defp sync(_account), do: :ok
end
```
