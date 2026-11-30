```elixir
defmodule MyApp.Events.CountersItemCreated do
  use Cratis.Chronicle.Events.EventType, id: "counters-item-created-v1"

  schema do
    field :name, :string
    field :initial_quantity, :string
  end
end

defmodule MyApp.Events.CountersItemRestocked do
  use Cratis.Chronicle.Events.EventType, id: "counters-item-restocked-v1"

  schema do
  end
end

defmodule MyApp.Events.CountersItemSold do
  use Cratis.Chronicle.Events.EventType, id: "counters-item-sold-v1"

  schema do
  end
end

defmodule MyApp.ReadModels.CountersInventoryItem do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{CountersItemCreated, CountersItemRestocked, CountersItemSold}

  schema do
    field :item_id, :string
    field :name, :string
    field :quantity, :integer
    field :restock_count, :integer
    field :sales_count, :integer
  end

  @impl true
  def define(projection) do
    projection
    |> from(CountersItemCreated,
      set: [item_id: :event_source_id, name: :name, quantity: :initial_quantity]
    )
    |> from(CountersItemRestocked,
      add: [quantity: 1],
      count: :restock_count
    )
    |> from(CountersItemSold,
      subtract: [quantity: 1],
      count: :sales_count
    )
  end
end
```
