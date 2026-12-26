```elixir
defmodule MyApp.ReadModels.ObservingOrder do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :status, :string
  end
end

defmodule MyApp.OrderListSubscription do
  alias MyApp.ReadModels.ObservingOrder

  # The caller stops watching with unsubscribe/1 when the list is no longer needed.
  def subscribe do
    {:ok, watcher} = Cratis.Chronicle.ReadModels.watch(ObservingOrder)
    watcher
  end

  def handle_next_change do
    receive do
      {:chronicle_read_model_changed, ObservingOrder, changeset} ->
        IO.puts("Changed: #{changeset.model_key}")
    end
  end

  def unsubscribe(watcher), do: Cratis.Chronicle.ReadModels.unwatch(watcher)
end
```
