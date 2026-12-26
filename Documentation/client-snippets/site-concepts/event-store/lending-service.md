```elixir
defmodule MyApp.Events.BookBorrowed do
  use Cratis.Chronicle.Events.EventType, id: "book-borrowed"

  schema do
    field :member, :string
    field :due_date, :string
  end
end

defmodule MyApp.LendingService do
  alias MyApp.Events.BookBorrowed

  def lend(book_id, member, due_date) do
    Cratis.Chronicle.append(book_id, %BookBorrowed{member: member, due_date: due_date})
  end
end
```
