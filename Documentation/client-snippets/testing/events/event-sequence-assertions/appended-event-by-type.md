```elixir
defmodule MyApp.Events.TestingSeqAssertByTypeAuthorRegistered do
  use Cratis.Chronicle.Events.EventType, id: "testing-seq-assert-by-type-author-registered"

  schema do
    field :name, :string
  end
end

defmodule MyApp.Events.TestingSeqAssertByTypeBookAdded do
  use Cratis.Chronicle.Events.EventType, id: "testing-seq-assert-by-type-book-added"

  schema do
    field :title, :string
  end
end

defmodule MyApp.TestingSeqAssertAppendedEventByTypeTest do
  use Cratis.Chronicle.Testing.Case,
    event_types: [MyApp.Events.TestingSeqAssertByTypeAuthorRegistered, MyApp.Events.TestingSeqAssertByTypeBookAdded]

  import Cratis.Chronicle.Testing.Assertions

  alias Cratis.Chronicle.EventSequences.EventLog
  alias MyApp.Events.{TestingSeqAssertByTypeAuthorRegistered, TestingSeqAssertByTypeBookAdded}

  test "an event of each type was appended somewhere in the sequence", %{chronicle: client} do
    author_id = "author-#{System.unique_integer([:positive])}"

    :ok = EventLog.append(author_id, %TestingSeqAssertByTypeAuthorRegistered{name: "Jane Smith"}, client: client)
    :ok = EventLog.append(author_id, %TestingSeqAssertByTypeBookAdded{title: "Clean Code"}, client: client)

    assert_appended(client, TestingSeqAssertByTypeAuthorRegistered)
    assert_appended(client, TestingSeqAssertByTypeBookAdded)
  end
end
```
