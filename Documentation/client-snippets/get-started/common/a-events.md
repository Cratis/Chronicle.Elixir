```elixir
defmodule MyApp.Events.GetStartedBookAdded do
  use Cratis.Chronicle.Events.EventType, id: "get-started-book-added"

  schema do
    field :title, :string
    field :isbn, :string
  end
end

defmodule MyApp.Events.GetStartedBookBorrowed do
  use Cratis.Chronicle.Events.EventType, id: "get-started-book-borrowed"

  schema do
    field :member_name, :string
  end
end

defmodule MyApp.Events.GetStartedBookReturned do
  use Cratis.Chronicle.Events.EventType, id: "get-started-book-returned"

  schema do
  end
end
```
