```elixir
defmodule MyApp.ReadModels.BorrowedBook do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :member_name, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.BookBorrowed, set: [id: :event_source_id, member_name: :member_name])
    |> removed_with(MyApp.Events.BookReturned, [])
  end
end
```
