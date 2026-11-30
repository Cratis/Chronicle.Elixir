```elixir
defmodule MyApp.Events.EcBookCreated do
  use Cratis.Chronicle.Events.EventType, id: "ec-book-created"

  schema do
    field :title, :string
    field :author, :string
  end
end

defmodule MyApp.ReadModels.EcBookInventory do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :title, :string
    field :author, :string
  end
end

defmodule MyApp.EcBookService do
  alias MyApp.Events.EcBookCreated
  alias MyApp.ReadModels.EcBookInventory

  # Good — fire and forget: don't wait for the projection before returning
  def create_book(book_id, title, author) do
    Cratis.Chronicle.append(book_id, %EcBookCreated{title: title, author: author})
    :ok
  end

  # Problematic — expecting immediate consistency
  def create_book_and_return(book_id, title, author) do
    create_book(book_id, title, author)

    # The projection may not have run yet — this can return nil or a stale instance
    Cratis.Chronicle.read_model(EcBookInventory, book_id)
  end
end
```
