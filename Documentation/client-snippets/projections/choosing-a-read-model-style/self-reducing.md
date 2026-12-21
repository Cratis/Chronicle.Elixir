```elixir
defmodule MyApp.ReadModels.ChoosingStyleBookStatusSelfReducing do
  use Cratis.Chronicle.ReadModels.ReadModel
  use Cratis.Chronicle.Reducers.Reducer, model: __MODULE__

  alias MyApp.Events.{
    ChoosingStyleBookBorrowed,
    ChoosingStyleBookRegistered,
    ChoosingStyleBookReturned
  }

  schema do
    field :id, :string
    field :title, :string, default: nil
    field :isbn, :string, default: nil
    field :is_borrowed, :boolean
    field :borrowed_by, :string, pii: true, default: nil
  end

  @impl true
  def reduce(%ChoosingStyleBookRegistered{} = event, _current, context) do
    %__MODULE__{id: context.event_source_id, title: event.title, isbn: event.isbn}
  end

  def reduce(%ChoosingStyleBookBorrowed{} = event, current, context) do
    book = current || %__MODULE__{id: context.event_source_id}
    %{book | is_borrowed: true, borrowed_by: event.member_name}
  end

  def reduce(%ChoosingStyleBookReturned{}, current, context) do
    book = current || %__MODULE__{id: context.event_source_id}
    %{book | is_borrowed: false, borrowed_by: nil}
  end
end
```
