```elixir
defmodule MyApp.Events.MbClearingChildItemAdded do
  use Cratis.Chronicle.Events.EventType, id: "mb-clearing-child-item-added"

  schema do
    field :item_id, :string
    field :note, :string
  end
end

defmodule MyApp.Events.MbClearingChildItemNoteCleared do
  use Cratis.Chronicle.Events.EventType, id: "mb-clearing-child-item-note-cleared"

  schema do
    field :item_id, :string
  end
end

defmodule MyApp.ReadModels.MbClearingChildItem do
  defstruct item_id: nil, note: nil
end

defmodule MyApp.ReadModels.MbClearingChildBasket do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :basket_id, :string
    field :items, {:list, MyApp.ReadModels.MbClearingChildItem}
  end

  @impl true
  def define(projection) do
    projection
    |> children(:items, [identified_by: :item_id], fn items ->
      items
      |> from(MyApp.Events.MbClearingChildItemAdded,
        key: :item_id,
        set: [item_id: :item_id, note: :note]
      )
      |> clear_with(MyApp.Events.MbClearingChildItemNoteCleared, [:note], key: :item_id)
    end)
  end
end
```
