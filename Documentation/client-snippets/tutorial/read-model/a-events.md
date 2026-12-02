```elixir
defmodule MyApp.Events.BookBorrowed do
  use Cratis.Chronicle.Events.EventType, id: "book-borrowed"

  schema do
    field :member_name, :string
  end
end

defmodule MyApp.Events.BookReturned do
  use Cratis.Chronicle.Events.EventType, id: "book-returned"

  schema do
  end
end
```
