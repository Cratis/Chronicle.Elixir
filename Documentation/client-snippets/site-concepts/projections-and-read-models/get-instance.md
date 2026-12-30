```elixir
alias MyApp.ReadModels.BookStatus

{:ok, status} = Cratis.Chronicle.ReadModels.get_instance_by_id(BookStatus, book_id)

if status do
  IO.puts("#{status.title}: #{if status.is_borrowed, do: status.borrowed_by, else: "on the shelf"}")
end
```
