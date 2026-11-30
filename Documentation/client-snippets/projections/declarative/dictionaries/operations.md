```elixir title="Dictionary operations keyed per event"
defmodule MyApp.Events.DecDictionaryItemSold do
  use Cratis.Chronicle.Events.EventType, id: "dec-dictionary-item-sold"

  schema do
    field :category, :string
    field :quantity, :integer
  end
end

defmodule MyApp.Events.DecDictionaryItemReturned do
  use Cratis.Chronicle.Events.EventType, id: "dec-dictionary-item-returned"

  schema do
    field :category, :string
    field :quantity, :integer
  end
end

defmodule MyApp.ReadModels.DecDictionarySales do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :units_by_category, :map
    field :sales_by_category, :map
    field :sales_by_user, :map
    field :first_sale_by_category, :map
  end
end

defmodule MyApp.Projections.DecDictionarySalesProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.DecDictionarySales

  alias MyApp.Events.{DecDictionaryItemReturned, DecDictionaryItemSold}

  @impl true
  def define(projection) do
    projection
    |> from(DecDictionaryItemSold,
      add: [units_by_category: {:entry, {:event_content, :category}, :quantity}],
      increment: [sales_by_category: {:event_content, :category}],
      count: [sales_by_user: {:caused_by, :subject}],
      set_once: [first_sale_by_category: {:entry, {:event_content, :category}, :occurred}]
    )
    |> from(DecDictionaryItemReturned,
      subtract: [units_by_category: {:entry, {:event_content, :category}, :quantity}],
      decrement: [sales_by_category: {:event_content, :category}]
    )
  end
end
```
