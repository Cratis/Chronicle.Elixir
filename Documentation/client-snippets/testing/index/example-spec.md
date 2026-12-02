```elixir
defmodule MyApp.Events.TestingIndexAuthorRegistered do
  use Cratis.Chronicle.Events.EventType, id: "testing-index-author-registered"

  schema do
    field :name, :string
  end
end

defmodule MyApp.ReadModels.TestingIndexAuthor do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.TestingIndexAuthorRegistered

  schema do
    field :id, :string
    field :name, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(TestingIndexAuthorRegistered, set: [id: :event_source_id, name: :name])
  end
end

defmodule MyApp.TestingIndexExampleSpecTest do
  use ExUnit.Case, async: true

  alias MyApp.Events.TestingIndexAuthorRegistered
  alias MyApp.ReadModels.TestingIndexAuthor

  test "projecting a registered author sets the author name" do
    author_id = "author-#{System.unique_integer([:positive])}"

    {:ok, author} =
      Cratis.Chronicle.Testing.Projections.apply_event(
        TestingIndexAuthor,
        nil,
        %TestingIndexAuthorRegistered{name: "Jane Austen"},
        author_id
      )

    assert author.name == "Jane Austen"
  end
end
```
