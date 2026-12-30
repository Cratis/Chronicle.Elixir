```elixir
defmodule MyApp.BookHistoryReader do
  alias Cratis.Chronicle.EventSequences.EventLog
  alias MyApp.Events.BookBorrowed

  def get_borrowings(book_id) do
    EventLog.get_for_event_source(book_id, event_types: [BookBorrowed])
  end
end
```
