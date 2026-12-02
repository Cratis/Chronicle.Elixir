# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.EventTypeTest do
  use ExUnit.Case, async: true

  defmodule TestEvent do
    use Cratis.Chronicle.Events.EventType, id: "test-event-v1"

    schema do
      field :field_a, :string, default: nil
      field :field_b, :string, default: nil
    end
  end

  defmodule TestEventWithGeneration do
    use Cratis.Chronicle.Events.EventType, id: "test-event-gen", generation: 3

    schema do
      field :data, :string, default: nil
    end
  end

  defmodule TestEventWithConstraints do
    use Cratis.Chronicle.Events.EventType, id: "test-event-constraints"

    schema do
      field :email, :string, default: nil
    end

    @unique :email
    unique_event_type()
    @remove_constraint :email
  end

  describe "use Cratis.Chronicle.Events.EventType" do
    test "exposes event type id" do
      assert TestEvent.__chronicle_event_type__(:id) == "test-event-v1"
    end

    test "defaults generation to 1" do
      assert TestEvent.__chronicle_event_type__(:generation) == 1
    end

    test "exposes explicit generation" do
      assert TestEventWithGeneration.__chronicle_event_type__(:generation) == 3
    end

    test "implements Cratis.Chronicle.Events.EventType behaviour" do
      assert function_exported?(TestEvent, :__chronicle_event_type__, 1)
    end

    test "exposes declared constraints" do
      assert TestEventWithConstraints.__chronicle_event_type__(:constraints) == %{
               unique: [:email],
               unique_event_type: [[]],
               remove_constraint: [:email]
             }
    end
  end

  defmodule NotAnEventType do
    defstruct [:value]
  end

  describe "event_type?/1" do
    test "is true for a module that uses Cratis.Chronicle.Events.EventType" do
      assert Cratis.Chronicle.Events.EventType.event_type?(TestEvent)
    end

    test "is false for an ordinary struct module" do
      refute Cratis.Chronicle.Events.EventType.event_type?(NotAnEventType)
    end

    test "is false for a module that does not exist" do
      refute Cratis.Chronicle.Events.EventType.event_type?(NotALoadedModule)
    end

    test "is false for a non-module value" do
      refute Cratis.Chronicle.Events.EventType.event_type?("not-a-module")
    end
  end
end
