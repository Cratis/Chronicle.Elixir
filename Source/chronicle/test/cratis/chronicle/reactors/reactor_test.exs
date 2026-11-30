# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.ReactorTest do
  use ExUnit.Case, async: true

  defmodule SomeEvent do
    use Cratis.Chronicle.Events.EventType, id: "some-event"

    schema do
      field :value, :string, default: nil
    end
  end

  defmodule AnotherEvent do
    use Cratis.Chronicle.Events.EventType, id: "another-event"

    schema do
      field :count, :string, default: nil
    end
  end

  defmodule TestReactor do
    use Cratis.Chronicle.Reactors.Reactor

    @impl true
    def handle(%SomeEvent{}, _context), do: :ok
    def handle(%AnotherEvent{}, _context), do: :ok
  end

  defmodule NamedReactor do
    use Cratis.Chronicle.Reactors.Reactor, id: "my-custom-reactor-id"

    @impl true
    def handle(%SomeEvent{}, _context), do: :ok
  end

  defmodule PinnedReactor do
    use Cratis.Chronicle.Reactors.Reactor, generation_delivery: :pinned

    @impl true
    def handle(%SomeEvent{}, _context), do: :ok
  end

  describe "use Cratis.Chronicle.Reactors.Reactor" do
    test "infers the handled event types from the handle/2 clauses" do
      handles = TestReactor.__chronicle_reactor__(:handles)
      assert SomeEvent in handles
      assert AnotherEvent in handles
    end

    test "derives a kebab-case id from the full module name" do
      assert TestReactor.__chronicle_reactor__(:id) ==
               "cratis-chronicle-reactor-test-test-reactor"
    end

    test "supports explicit id" do
      assert NamedReactor.__chronicle_reactor__(:id) == "my-custom-reactor-id"
    end

    test "implements Cratis.Chronicle.Reactors.Reactor behaviour" do
      assert function_exported?(TestReactor, :handle, 2)
    end

    test "defaults generation_delivery to unset (client default applies)" do
      assert TestReactor.__chronicle_reactor__(:generation_delivery) == nil
    end

    test "supports an explicit generation_delivery option" do
      assert PinnedReactor.__chronicle_reactor__(:generation_delivery) == :pinned
    end
  end
end
