```elixir
defmodule MyApp.Events.ChoosingStyleBookRegistered do
  use Cratis.Chronicle.Events.EventType, id: "choosing-style-book-registered"

  schema do
    field :title, :string
    field :isbn, :string
  end
end

defmodule MyApp.Events.ChoosingStyleBookBorrowed do
  use Cratis.Chronicle.Events.EventType, id: "choosing-style-book-borrowed"

  schema do
    field :member_name, :string, pii: true
  end

end

defmodule MyApp.Events.ChoosingStyleBookReturned do
  use Cratis.Chronicle.Events.EventType, id: "choosing-style-book-returned"

  schema do
  end
end
```
