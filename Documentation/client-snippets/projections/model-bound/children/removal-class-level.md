```elixir
# Elixir has no separate child-type module to carry a class-level removal attribute — a child's
# `removed_with` always lives inside the owning `children` block, so this is the same declaration
# as the property-level form.
defmodule MyApp.Events.MbChildrenLineItemAddedForClassRemoval do
  use Cratis.Chronicle.Events.EventType, id: "mb-children-line-item-added-for-class-removal"

  schema do
    field :line_item_id, :string
    field :product_name, :string
  end
end

defmodule MyApp.Events.MbChildrenLineItemRemovedClassLevel do
  use Cratis.Chronicle.Events.EventType, id: "mb-children-line-item-removed-class-level"

  schema do
    field :line_item_id, :string
  end
end

defmodule MyApp.ReadModels.MbChildrenRemovableLineClassLevel do
  defstruct line_item_id: nil, product_name: nil
end

defmodule MyApp.ReadModels.MbChildrenOrderWithClassLevelRemoval do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :order_id, :string
    field :lines, {:list, MyApp.ReadModels.MbChildrenRemovableLineClassLevel}
  end

  @impl true
  def define(projection) do
    projection
    |> children(:lines, [identified_by: :line_item_id], fn lines ->
      lines
      |> from(MyApp.Events.MbChildrenLineItemAddedForClassRemoval,
        key: :line_item_id,
        set: [line_item_id: :line_item_id, product_name: :product_name]
      )
      |> removed_with(MyApp.Events.MbChildrenLineItemRemovedClassLevel, key: :line_item_id)
    end)
  end
end
```
