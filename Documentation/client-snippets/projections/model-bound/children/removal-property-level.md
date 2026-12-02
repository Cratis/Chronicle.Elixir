```elixir
defmodule MyApp.Events.MbChildrenLineItemAddedForRemoval do
  use Cratis.Chronicle.Events.EventType, id: "mb-children-line-item-added-for-removal"

  schema do
    field :line_item_id, :string
    field :product_name, :string
  end
end

defmodule MyApp.Events.MbChildrenLineItemRemoved do
  use Cratis.Chronicle.Events.EventType, id: "mb-children-line-item-removed"

  schema do
    field :line_item_id, :string
  end
end

defmodule MyApp.ReadModels.MbChildrenRemovableLine do
  defstruct line_item_id: nil, product_name: nil
end

defmodule MyApp.ReadModels.MbChildrenOrderWithRemoval do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :order_id, :string
    field :lines, {:list, MyApp.ReadModels.MbChildrenRemovableLine}
  end

  @impl true
  def define(projection) do
    projection
    |> children(:lines, [identified_by: :line_item_id], fn lines ->
      lines
      |> from(MyApp.Events.MbChildrenLineItemAddedForRemoval,
        key: :line_item_id,
        set: [line_item_id: :line_item_id, product_name: :product_name]
      )
      |> removed_with(MyApp.Events.MbChildrenLineItemRemoved, key: :line_item_id)
    end)
  end
end
```
