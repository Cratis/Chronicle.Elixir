```elixir
defmodule MyApp.ReadModels.ObservingConfirmedOrder do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :status, :string
  end
end

defmodule MyApp.ConfirmedOrderSubscription do
  alias MyApp.ReadModels.ObservingConfirmedOrder

  def subscribe do
    {:ok, watcher} = Cratis.Chronicle.ReadModels.watch(ObservingConfirmedOrder)
    watcher
  end

  def handle_next_change do
    # Filtering happens client-side, in the process receiving the changes.
    receive do
      {:chronicle_read_model_changed, ObservingConfirmedOrder, changeset} ->
        if changeset.read_model && changeset.read_model.status == "confirmed" do
          IO.puts("Confirmed: #{changeset.model_key}")
        end
    end
  end
end
```
