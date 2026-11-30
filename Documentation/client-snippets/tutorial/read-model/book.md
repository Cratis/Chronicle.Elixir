```elixir
defmodule MyApp.ReadModels.Book do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :title, :string
    field :isbn, :string
    field :on_loan, :boolean
    field :borrowed_by, :string, default: nil
  end

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.BookAdded,
      set: [id: :event_source_id, title: :title, isbn: :isbn, on_loan: false]
    )
    |> from(MyApp.Events.BookBorrowed, set: [on_loan: true, borrowed_by: :member_name])
    |> from(MyApp.Events.BookReturned, set: [on_loan: false])
  end
end
```
