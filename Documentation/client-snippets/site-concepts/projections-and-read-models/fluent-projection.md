```elixir
defmodule MyApp.Projections.BookStatusProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.BookStatus

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.BookRegistered,
      set: [id: :event_source_id, is_borrowed: false],
      clear: [:borrowed_by]
    )
    |> from(MyApp.Events.BookBorrowed,
      set: [id: :event_source_id, is_borrowed: true, borrowed_by: :member_name]
    )
    |> from(MyApp.Events.BookReturned,
      set: [id: :event_source_id, is_borrowed: false],
      clear: [:borrowed_by]
    )
  end
end
```
