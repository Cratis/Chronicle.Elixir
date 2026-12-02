```elixir title="A child collection declared on the field"
defmodule MyApp.Events.DeclBasketCreated do
  use Cratis.Chronicle.Events.EventType, id: "decl-basket-created-v1"

  schema do
    field :owner, :string
  end
end

defmodule MyApp.Events.DeclItemAdded do
  use Cratis.Chronicle.Events.EventType, id: "decl-item-added-v1"

  schema do
    field :basket_id, :string
    field :item_id, :string
    field :name, :string
    field :quantity, :integer
  end
end

defmodule MyApp.Events.DeclItemRemoved do
  use Cratis.Chronicle.Events.EventType, id: "decl-item-removed-v1"

  schema do
    field :basket_id, :string
    field :item_id, :string
  end
end

defmodule MyApp.ReadModels.DeclBasketItem do
  use Cratis.Chronicle.Schema

  schema do
    field :item_id, :string
    field :name, :string
    field :quantity, :integer
  end
end

defmodule MyApp.ReadModels.DeclBasket do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{DeclBasketCreated, DeclItemAdded, DeclItemRemoved}
  alias MyApp.ReadModels.DeclBasketItem

  from_event DeclBasketCreated

  schema do
    field :owner, :string

    field :items, {:list, DeclBasketItem},
      children_from: {DeclItemAdded, key: :item_id, parent_key: :basket_id},
      removed_with: {DeclItemRemoved, key: :item_id, parent_key: :basket_id}
  end
end
```
