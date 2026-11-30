```elixir
defmodule MyApp.Events.ScenariosReactReturnBookReserved do
  use Cratis.Chronicle.Events.EventType, id: "scenarios-react-return-book-reserved"

  schema do
    field :isbn, :string
  end
end

defmodule MyApp.Events.ScenariosReactReturnStockDecreased do
  use Cratis.Chronicle.Events.EventType, id: "scenarios-react-return-stock-decreased"

  schema do
    field :isbn, :string
    field :quantity, :string
  end
end

defmodule MyApp.Reactors.ScenariosReactReturnStockKeeping do
  # Without `once_only`, a replay of this reactor appends StockDecreased again.
  use Cratis.Chronicle.Reactors.Reactor,
    once_only: [MyApp.Events.ScenariosReactReturnBookReserved]

  alias MyApp.Events.{ScenariosReactReturnBookReserved, ScenariosReactReturnStockDecreased}

  # The returned event is appended to the same event source as a side effect.
  @impl true
  def handle(%ScenariosReactReturnBookReserved{isbn: isbn}, _context) do
    {:ok, %ScenariosReactReturnStockDecreased{isbn: isbn, quantity: 1}}
  end
end
```
