```elixir
defmodule MyApp.Events.IndexAccountOpened do
  use Cratis.Chronicle.Events.EventType, id: "index-account-opened-v1"

  schema do
    field :name, :string
    field :initial_balance, :string
  end
end

defmodule MyApp.ReadModels.IndexAccountInfo do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.IndexAccountOpened

  schema do
    field :id, :string
    field :name, :string
    field :balance, :integer
  end

  @impl true
  def define(projection) do
    projection
    |> from(IndexAccountOpened,
      set: [id: :event_source_id, name: :name, balance: :initial_balance]
    )
  end
end
```
