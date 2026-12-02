```elixir
defmodule MyApp.ReadModels.ChoosingStyleBookStatusModelBound do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :title, :string
    field :isbn, :string
    field :is_borrowed, :boolean
    field :borrowed_by, :string, pii: true
  end

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.ChoosingStyleBookRegistered,
      set: [id: :event_source_id, title: :title, isbn: :isbn, is_borrowed: false],
      clear: [:borrowed_by]
    )
    |> from(MyApp.Events.ChoosingStyleBookBorrowed,
      set: [id: :event_source_id, is_borrowed: true, borrowed_by: :member_name]
    )
    |> from(MyApp.Events.ChoosingStyleBookReturned,
      set: [id: :event_source_id, is_borrowed: false],
      clear: [:borrowed_by]
    )
  end
end
```
