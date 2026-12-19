```elixir
defmodule MyApp.Events.StructuralDepsBookBorrowed do
  use Cratis.Chronicle.Events.EventType, id: "structural-deps-book-borrowed"

  schema do
    field :book_id, :string
  end
end

defmodule MyApp.Events.StructuralDepsBookReturned do
  use Cratis.Chronicle.Events.EventType, id: "structural-deps-book-returned"

  schema do
    field :book_id, :string
  end
end

defmodule MyApp.ReadModels.StructuralDepsBorrowedBook do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :book_id, :string
  end
end

defmodule MyApp.Projections.StructuralDepsBorrowedBooks do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.StructuralDepsBorrowedBook

  alias MyApp.Events.StructuralDepsBookBorrowed

  @impl true
  def define(projection), do: from(projection, StructuralDepsBookBorrowed)
end

defmodule MyApp.StructuralDepsBookArtifacts do
  alias MyApp.Events.{StructuralDepsBookBorrowed, StructuralDepsBookReturned}
  alias MyApp.Projections.StructuralDepsBorrowedBooks

  # Supply module lists as client options instead of implementing a provider.
  def options do
    [
      event_types: [StructuralDepsBookBorrowed, StructuralDepsBookReturned],
      projections: [StructuralDepsBorrowedBooks]
    ]
  end
end
```
