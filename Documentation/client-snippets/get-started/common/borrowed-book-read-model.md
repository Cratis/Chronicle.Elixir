```elixir
defmodule MyApp.ReadModels.GetStartedBorrowedBook do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :member_name, :string
  end

  from MyApp.Events.GetStartedBookBorrowed,
    set: [id: :event_source_id, member_name: :member_name]

  removed_with MyApp.Events.GetStartedBookReturned, []
end
```
