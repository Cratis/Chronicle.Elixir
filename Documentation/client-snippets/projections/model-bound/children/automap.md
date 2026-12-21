```elixir
defmodule MyApp.Events.MbChildrenAutoMapLineItemAdded do
  use Cratis.Chronicle.Events.EventType, id: "mb-children-auto-map-line-item-added"

  schema do
    field :item_id, :uuid
    field :product_name, :string
    field :quantity, :integer
    field :price, :float
  end
end

defmodule MyApp.ReadModels.MbChildrenAutoMapLineItem do
  use Cratis.Chronicle.Schema

  schema do
    field :id, :uuid
    field :product_name, :string
    field :quantity, :integer
    field :price, :float
  end
end

defmodule MyApp.ReadModels.MbChildrenAutoMapOrder do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.MbChildrenAutoMapLineItemAdded
  alias MyApp.ReadModels.MbChildrenAutoMapLineItem

  schema do
    field :order_id, :uuid, set_from_event_source_id: MbChildrenAutoMapLineItemAdded

    # item_id sets the child's id; same-named fields map automatically.
    field :items, {:list, MbChildrenAutoMapLineItem},
      children_from: {MbChildrenAutoMapLineItemAdded, key: :item_id, identified_by: :id}
  end
end
```
