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

  children :items, identified_by: :item_id do
    from MyApp.Events.MbClearingChildItemAdded,
      key: :item_id,
      set: [item_id: :item_id, note: :note]

    # The clearing event has to reach the child through the same `children` block the child's
    # own `from` is declared in, with the key that identifies which item to clear.
    clear_with MyApp.Events.MbClearingChildItemNoteCleared, [:note], key: :item_id
  end
end
```
