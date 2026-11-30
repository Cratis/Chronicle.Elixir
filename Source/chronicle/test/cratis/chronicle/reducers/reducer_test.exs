# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.ReducerTest do
  use ExUnit.Case, async: true

  defmodule MyEvent do
    use Cratis.Chronicle.Events.EventType, id: "my-event"
    defstruct [:amount]
  end

  defmodule MyReadModel do
    use Cratis.Chronicle.ReadModels.ReadModel
    defstruct [:total]
  end

  defmodule TestReducer do
    use Cratis.Chronicle.Reducers.Reducer, model: MyReadModel

    @handles MyEvent

    @impl true
    def reduce(%MyEvent{} = event, nil, _context) do
      %MyReadModel{total: event.amount}
    end

    def reduce(%MyEvent{} = event, model, _context) do
      %{model | total: model.total + event.amount}
    end
  end

  defmodule PassiveReducer do
    use Cratis.Chronicle.Reducers.Reducer, model: MyReadModel, active: false

    @handles MyEvent

    @impl true
    def reduce(%MyEvent{} = event, nil, _context), do: %MyReadModel{total: event.amount}
  end

  defmodule PinnedReducer do
    use Cratis.Chronicle.Reducers.Reducer, model: MyReadModel, generation_delivery: :pinned

    @handles MyEvent

    @impl true
    def reduce(%MyEvent{} = event, nil, _context), do: %MyReadModel{total: event.amount}
  end

  describe "use Cratis.Chronicle.Reducers.Reducer" do
    test "exposes the model module" do
      assert TestReducer.__chronicle_reducer__(:model) == MyReadModel
    end

    test "accumulates @handles event types" do
      assert MyEvent in TestReducer.__chronicle_reducer__(:handles)
    end

    test "derives a kebab-case id from the full module name" do
      assert TestReducer.__chronicle_reducer__(:id) ==
               "cratis-chronicle-reducer-test-test-reducer"
    end

    test "defaults active to true" do
      assert TestReducer.__chronicle_reducer__(:active) == true
    end

    test "supports an explicit active: false for a passive reducer" do
      assert PassiveReducer.__chronicle_reducer__(:active) == false
    end

    test "defaults generation_delivery to unset (client default applies)" do
      assert TestReducer.__chronicle_reducer__(:generation_delivery) == nil
    end

    test "supports an explicit generation_delivery option" do
      assert PinnedReducer.__chronicle_reducer__(:generation_delivery) == :pinned
    end

    test "reduce/3 builds initial model" do
      result = TestReducer.reduce(%MyEvent{amount: 100}, nil, %{})
      assert result == %MyReadModel{total: 100}
    end

    test "reduce/3 accumulates state" do
      model = TestReducer.reduce(%MyEvent{amount: 100}, nil, %{})
      result = TestReducer.reduce(%MyEvent{amount: 50}, model, %{})
      assert result == %MyReadModel{total: 150}
    end
  end
end
