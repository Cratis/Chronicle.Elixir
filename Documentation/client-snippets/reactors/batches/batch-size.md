```elixir
defmodule MyApp.Events.ProductListed do
  use Cratis.Chronicle.Events.EventType, id: "product-listed"

  schema do
    field :name, :string
  end
end

defmodule MyApp.Reactors.ProductSearchIndexer do
  use Cratis.Chronicle.Reactors.Reactor,
    batch_size: [max_events: 50, max_bytes: 1_048_576]

  alias MyApp.Events.ProductListed

  # One call per page of at most 50 events (or 1 MiB), whichever bound is reached first.
  @observes ProductListed
  def index(batch, _context) do
    names = Enum.map(batch, fn {%ProductListed{name: name}, _context} -> name end)
    send_to_search(names)
    batch
  end

  defp send_to_search(_names), do: :ok
end
```
