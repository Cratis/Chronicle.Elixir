```elixir
defmodule MyApp.Events.TestingSeqAssertPositionAuthorRegistered do
  use Cratis.Chronicle.Events.EventType, id: "testing-seq-assert-position-author-registered"

  schema do
    field :name, :string
  end
end

defmodule MyApp.Events.TestingSeqAssertPositionBookAdded do
  use Cratis.Chronicle.Events.EventType, id: "testing-seq-assert-position-book-added"

  schema do
    field :title, :string
  end
end

defmodule MyApp.TestingSeqAssertAppendedEventAtPositionTest do
  use Cratis.Chronicle.Testing.Case,
    event_types: [MyApp.Events.TestingSeqAssertPositionAuthorRegistered, MyApp.Events.TestingSeqAssertPositionBookAdded]

  alias Cratis.Chronicle.EventSequences.EventLog
  alias MyApp.Events.{TestingSeqAssertPositionAuthorRegistered, TestingSeqAssertPositionBookAdded}

  test "each event sits at the sequence number it was appended at", %{chronicle: client} do
    author_id = "author-#{System.unique_integer([:positive])}"

    :ok = EventLog.append(author_id, %TestingSeqAssertPositionAuthorRegistered{name: "Jane Smith"}, client: client)
    :ok = EventLog.append(author_id, %TestingSeqAssertPositionBookAdded{title: "Clean Code"}, client: client)

    appended = Cratis.Chronicle.Testing.appended_events(client, author_id)

    assert [
             %{event: %TestingSeqAssertPositionAuthorRegistered{}, context: %{sequence_number: 0}},
             %{event: %TestingSeqAssertPositionBookAdded{}, context: %{sequence_number: 1}}
           ] = appended
  end
end
```
