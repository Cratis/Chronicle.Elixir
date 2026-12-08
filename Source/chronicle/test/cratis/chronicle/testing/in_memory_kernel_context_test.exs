# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Testing.InMemoryKernelContextTest do
  use Cratis.Chronicle.Testing.Case,
    event_types: [Cratis.Chronicle.Testing.InMemoryKernelContextTest.Noted]

  alias Cratis.Chronicle.EventSequences.EventLog
  alias Cratis.Chronicle.Identity

  defmodule Noted do
    use Cratis.Chronicle.Events.EventType, id: "in-memory-context-noted"

    schema do
      field :text, :string
    end
  end

  test "stamps the time of the append and the identity it was made under, as the kernel does",
       %{chronicle: client} do
    before = DateTime.utc_now()

    :ok =
      EventLog.append("n-1", %Noted{text: "a"},
        client: client,
        identity: Identity.new("sub-1", "Alice")
      )

    assert [appended] = Cratis.Chronicle.Testing.appended_events(client, "n-1")

    assert {:ok, occurred, _} = DateTime.from_iso8601(appended.context.occurred)
    assert DateTime.compare(occurred, before) in [:gt, :eq]
    assert appended.context.caused_by.name == "Alice"
    assert appended.context.caused_by.subject == "sub-1"
  end

  test "keeps the time the caller gives", %{chronicle: client} do
    at = ~U[2026-01-02 03:04:05Z]
    :ok = EventLog.append("n-2", %Noted{text: "b"}, client: client, occurred: at)

    assert [appended] = Cratis.Chronicle.Testing.appended_events(client, "n-2")
    assert {:ok, ^at, _} = DateTime.from_iso8601(appended.context.occurred)
  end
end
