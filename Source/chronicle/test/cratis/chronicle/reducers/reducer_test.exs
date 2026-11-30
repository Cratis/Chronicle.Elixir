# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.ReducerTest do
  use ExUnit.Case, async: true

  defmodule MyEvent do
    use Cratis.Chronicle.Events.EventType, id: "my-event"

    schema do
      field :amount, :string, default: nil
    end
  end

  defmodule MyReadModel do
    use Cratis.Chronicle.ReadModels.ReadModel

    schema do
      field :total, :string, default: nil
    end
  end

  defmodule TestReducer do
    use Cratis.Chronicle.Reducers.Reducer, model: MyReadModel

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

    @impl true
    def reduce(%MyEvent{} = event, nil, _context), do: %MyReadModel{total: event.amount}
  end

  defmodule PinnedReducer do
    use Cratis.Chronicle.Reducers.Reducer, model: MyReadModel, generation_delivery: :pinned

    @impl true
    def reduce(%MyEvent{} = event, nil, _context), do: %MyReadModel{total: event.amount}
  end

  describe "use Cratis.Chronicle.Reducers.Reducer" do
    test "exposes the model module" do
      assert TestReducer.__chronicle_reducer__(:model) == MyReadModel
    end

    test "infers the handled event types from the reduce/3 clauses" do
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

  describe "inferring handled events" do
    defmodule OtherEvent do
      use Cratis.Chronicle.Events.EventType

      schema do
        field :amount, :string, default: nil
      end
    end

    defmodule InferringReducer do
      use Cratis.Chronicle.Reducers.Reducer, model: Cratis.Chronicle.ReducerTest.MyReadModel

      alias Cratis.Chronicle.ReducerTest.MyEvent

      @impl true
      def reduce(event = %MyEvent{}, model, _context), do: model || event
      def reduce(%OtherEvent{} = _event, model, _context), do: model
      def reduce(_ignored, model, _context), do: model
    end

    test "reads aliased and bound struct patterns, once each, and ignores a catch-all clause" do
      assert InferringReducer.__chronicle_reducer__(:handles) == [MyEvent, OtherEvent]
    end

    defmodule GuardedReducer do
      use Cratis.Chronicle.Reducers.Reducer, model: Cratis.Chronicle.ReducerTest.MyReadModel

      alias Cratis.Chronicle.ReducerTest.MyEvent

      @impl true
      def reduce(%event_type{} = _event, model, _context)
          when is_map(model) and event_type in [MyEvent, OtherEvent],
          do: model
    end

    test "reads the events of a %type{} pattern from its `type in [...]` guard" do
      assert GuardedReducer.__chronicle_reducer__(:handles) == [MyEvent, OtherEvent]
    end

    test "refuses a %type{} guard it cannot read the events from" do
      assert_raise CompileError, ~r/literal list/, fn ->
        defmodule UnreadableGuard do
          use Cratis.Chronicle.Reducers.Reducer, model: Cratis.Chronicle.ReducerTest.MyReadModel

          @events [Cratis.Chronicle.ReducerTest.MyEvent]

          @impl true
          def reduce(%type{}, model, _context) when type in @events, do: model
        end
      end
    end

    test "refuses @handles, which 5.0 removed" do
      error =
        assert_raise CompileError, fn ->
          defmodule StillDeclaresHandles do
            use Cratis.Chronicle.Reducers.Reducer, model: Cratis.Chronicle.ReducerTest.MyReadModel

            @handles Cratis.Chronicle.ReducerTest.MyEvent

            @impl true
            def reduce(%Cratis.Chronicle.ReducerTest.MyEvent{}, model, _context), do: model
          end
        end

      assert Exception.message(error) =~ "@handles was removed"
    end
  end

  describe "initial/1" do
    defmodule StartingReducer do
      use Cratis.Chronicle.Reducers.Reducer, model: Cratis.Chronicle.ReducerTest.MyReadModel

      @impl true
      def initial(context), do: %MyReadModel{total: context.opening}

      @impl true
      def reduce(%MyEvent{amount: amount}, model, _context),
        do: %{model | total: model.total + amount}
    end

    test "is the model the first event of an event source is reduced into" do
      assert Cratis.Chronicle.Reducers.Reducer.apply_event(
               StartingReducer,
               %MyEvent{amount: 5},
               nil,
               %{opening: 10}
             ) == %MyReadModel{total: 15}
    end

    test "is not used once the event source has a model" do
      assert Cratis.Chronicle.Reducers.Reducer.apply_event(
               StartingReducer,
               %MyEvent{amount: 5},
               %MyReadModel{total: 1},
               %{opening: 10}
             ) == %MyReadModel{total: 6}
    end
  end
end
