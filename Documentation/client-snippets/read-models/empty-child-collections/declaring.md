```elixir
defmodule MyApp.Events.EmptyChildrenOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "empty-children-order-placed"

  schema do
    field :customer, :string
  end
end

defmodule MyApp.Events.EmptyChildrenLineItemAdded do
  use Cratis.Chronicle.Events.EventType, id: "empty-children-line-item-added"

  schema do
    field :item_id, :uuid
    field :product_name, :string
    field :quantity, :integer
  end
end

defmodule MyApp.ReadModels.EmptyChildrenLineItem do
  use Cratis.Chronicle.Schema

  schema do
    field :id, :uuid
    field :product_name, :string
    field :quantity, :integer
  end
end

defmodule MyApp.ReadModels.EmptyChildrenOrder do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{EmptyChildrenLineItemAdded, EmptyChildrenOrderPlaced}
  alias MyApp.ReadModels.EmptyChildrenLineItem

  from_event EmptyChildrenOrderPlaced

  schema do
    field :order_id, :uuid, set_from_event_source_id: EmptyChildrenOrderPlaced
    field :customer, :string

    # With no stored value, the list takes its default of [].
    field :lines, {:list, EmptyChildrenLineItem},
      children_from: {EmptyChildrenLineItemAdded, key: :item_id, identified_by: :id}
  end
end

defmodule MyApp.ReadModels.EmptyChildrenDraftOrder do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{EmptyChildrenLineItemAdded, EmptyChildrenOrderPlaced}
  alias MyApp.ReadModels.EmptyChildrenLineItem

  from_event EmptyChildrenOrderPlaced

  schema do
    field :draft_order_id, :uuid, set_from_event_source_id: EmptyChildrenOrderPlaced
    field :customer, :string

    # Missing stays nil; a stored empty list still decodes as [].
    field :lines, {:list, EmptyChildrenLineItem},
      default: nil,
      children_from: {EmptyChildrenLineItemAdded, key: :item_id, identified_by: :id}
  end
end
```
