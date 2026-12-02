# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Registration.ExpressionShorthandTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Registration.Coordinator

  test ":occurred maps to the event context property the kernel understands" do
    assert Coordinator.build_properties(set: [changed_at: :occurred]) ==
             %{"changed_at" => "$eventContext(Occurred)"}
  end

  test "the legacy $occurred string is translated instead of being rejected by the kernel" do
    assert Coordinator.build_properties(set: [changed_at: "$occurred"]) ==
             %{"changed_at" => "$eventContext(Occurred)"}
  end

  test "event context paths and the event source id keep working" do
    assert Coordinator.build_properties(
             set: [id: :event_source_id, seen: "$eventContext(SequenceNumber)"]
           ) == %{"id" => "$eventSourceId", "seen" => "$eventContext(SequenceNumber)"}
  end

  test "a field named id is passed through unchanged" do
    assert Coordinator.build_properties(set: [id: :account_id]) == %{"id" => "accountId"}
  end

  test "{:value, constant} sets a constant of any type, as the .NET ToValue does" do
    assert Coordinator.build_properties(
             set: [
               title: {:value, "Credential created"},
               kind: {:value, :started},
               from: {:value, ~U[2026-04-01 00:00:00Z]},
               limit: {:value, 5},
               nothing: {:value, nil}
             ]
           ) == %{
             "title" => "$value(Credential created)",
             "kind" => "$value(started)",
             "from" => "$value(2026-04-01T00:00:00Z)",
             "limit" => "$value(5)",
             "nothing" => "$null"
           }
  end

  test "a constant the kernel cannot read back is refused when the projection is built" do
    assert_raise ArgumentError, ~r/cannot be set from a projection/, fn ->
      Coordinator.build_properties(set: [title: {:value, "Renamed (twice)"}])
    end
  end

  test "{:event_context, path} reads a property of the event context" do
    assert Coordinator.build_properties(
             set: [
               seen: {:event_context, :sequence_number},
               type: {:event_context, "EventType.Id"}
             ]
           ) == %{
             "seen" => "$eventContext(SequenceNumber)",
             "type" => "$eventContext(EventType.Id)"
           }
  end
end
