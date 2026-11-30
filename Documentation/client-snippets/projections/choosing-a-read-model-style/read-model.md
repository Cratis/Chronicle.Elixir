```elixir
defmodule MyApp.ReadModels.ChoosingStyleBookStatus do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :title, :string
    field :isbn, :string
    field :is_borrowed, :boolean
    field :borrowed_by, :string, pii: true
  end

end
```
