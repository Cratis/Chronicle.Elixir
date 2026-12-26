```elixir
defmodule MyApp.Events.TaggingCatalogItemImported do
  use Cratis.Chronicle.Events.EventType, id: "tagging-catalog-item-imported"

  schema do
    field :sku, :string
  end
end

defmodule MyApp.Reactors.TaggingCatalogImportTracker do
  use Cratis.Chronicle.Reactors.Reactor

  alias MyApp.Events.TaggingCatalogItemImported

  @impl true
  def handle(%TaggingCatalogItemImported{sku: sku}, context) do
    # named_tags is a map of tag name to value.
    batch_id = Map.get(context.named_tags, "import-batch")

    IO.puts("#{sku} imported in batch #{batch_id}")
    :ok
  end
end
```
