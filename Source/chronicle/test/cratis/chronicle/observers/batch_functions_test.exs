# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Observers.BatchFunctionsTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Observers.{
    BatchFunctionObservesUnknownEventType,
    BatchFunctions,
    EventTypeObservedByMoreThanOneFunction,
    InvalidBatchFunction,
    ObservesOnlyOnBatchFunctions,
    ReducerHasMoreThanOneBatchFunction,
    ReducerMixesBatchAndPerEventFunctions
  }

  defmodule Registered do
    use Cratis.Chronicle.Events.EventType, id: "batch-functions-registered"

    schema do
      field :name, :string, default: nil
    end
  end

  defmodule Renamed do
    use Cratis.Chronicle.Events.EventType, id: "batch-functions-renamed"

    schema do
      field :name, :string, default: nil
    end
  end

  defmodule EmailChanged do
    use Cratis.Chronicle.Events.EventType, id: "batch-functions-email-changed"

    schema do
      field :email, :string, default: nil
    end
  end

  defmodule Model do
    use Cratis.Chronicle.ReadModels.ReadModel

    schema do
      field :name, :string, default: nil
    end
  end

  defmodule MixedReactor do
    use Cratis.Chronicle.Reactors.Reactor

    @observes Registered
    @observes Renamed
    def index(batch, _context), do: batch

    @impl true
    def handle(%EmailChanged{}, _context), do: :ok
  end

  defmodule TwoBatchReactor do
    use Cratis.Chronicle.Reactors.Reactor

    @observes Registered
    def index(_batch, _context), do: :ok

    @observes Renamed
    def audit(_batch, _context), do: :ok
  end

  defmodule BatchReducer do
    use Cratis.Chronicle.Reducers.Reducer, model: Model

    @observes Registered
    @observes Renamed
    def fold(_batch, current, _context), do: current
  end

  describe "discovering batch functions" do
    test "registers the event types of batch functions and per-event handlers" do
      assert MixedReactor.__chronicle_reactor__(:handles) == [Registered, Renamed, EmailChanged]
      assert MixedReactor.__chronicle_reactor__(:per_event) == [EmailChanged]
    end

    test "pairs each batch function with the event types it observes" do
      assert BatchFunctions.validate!(:reactor, MixedReactor) == %{
               batch: [index: [Registered, Renamed]],
               per_event: [EmailChanged]
             }

      assert BatchFunctions.validate!(:reactor, TwoBatchReactor).batch == [
               index: [Registered],
               audit: [Renamed]
             ]
    end

    test "lets a reducer fold with one batch function" do
      assert BatchFunctions.validate!(:reducer, BatchReducer) == %{
               batch: [fold: [Registered, Renamed]],
               per_event: []
             }

      assert BatchReducer.__chronicle_reducer__(:handles) == [Registered, Renamed]
    end
  end

  describe "refusing an observer whose event types reach more than one function" do
    defmodule ObservedAndHandled do
      use Cratis.Chronicle.Reactors.Reactor

      @observes Registered
      def index(_batch, _context), do: :ok

      @impl true
      def handle(%Registered{}, _context), do: :ok
    end

    defmodule ObservedTwice do
      use Cratis.Chronicle.Reactors.Reactor

      @observes Registered
      def index(_batch, _context), do: :ok

      @observes Registered
      def audit(_batch, _context), do: :ok
    end

    test "an event type observed by a batch function and handled per event" do
      assert_raise EventTypeObservedByMoreThanOneFunction, fn ->
        BatchFunctions.validate!(:reactor, ObservedAndHandled)
      end
    end

    test "an event type observed by two batch functions" do
      assert_raise EventTypeObservedByMoreThanOneFunction, fn ->
        BatchFunctions.validate!(:reactor, ObservedTwice)
      end
    end
  end

  describe "refusing a batch function with the wrong shape" do
    defmodule ObservesOnHandle do
      use Cratis.Chronicle.Reactors.Reactor

      @observes Registered
      @impl true
      def handle(_event, _context), do: :ok
    end

    defmodule WrongArity do
      use Cratis.Chronicle.Reactors.Reactor

      @observes Registered
      def index(_batch), do: :ok
    end

    defmodule ObservesSomethingElse do
      use Cratis.Chronicle.Reactors.Reactor

      @observes String
      def index(_batch, _context), do: :ok
    end

    test "@observes on a per-event callback" do
      assert_raise ObservesOnlyOnBatchFunctions, fn ->
        BatchFunctions.validate!(:reactor, ObservesOnHandle)
      end
    end

    test "a reactor batch function that does not take (batch, context)" do
      assert_raise InvalidBatchFunction, fn -> BatchFunctions.validate!(:reactor, WrongArity) end
    end

    test "a batch function observing a module that is not an event type" do
      assert_raise BatchFunctionObservesUnknownEventType, fn ->
        BatchFunctions.validate!(:reactor, ObservesSomethingElse)
      end
    end
  end

  describe "refusing a reducer that is not a single fold" do
    defmodule MixedReducer do
      use Cratis.Chronicle.Reducers.Reducer, model: Model

      @observes Registered
      def fold(_batch, current, _context), do: current

      @impl true
      def reduce(%Renamed{}, current, _context), do: current
    end

    defmodule TwoFoldReducer do
      use Cratis.Chronicle.Reducers.Reducer, model: Model

      @observes Registered
      def fold(_batch, current, _context), do: current

      @observes Renamed
      def other_fold(_batch, current, _context), do: current
    end

    defmodule ObservesOnReduce do
      use Cratis.Chronicle.Reducers.Reducer, model: Model

      @observes Registered
      @impl true
      def reduce(_event, current, _context), do: current
    end

    test "a batch function and per-event reduce/3" do
      assert_raise ReducerMixesBatchAndPerEventFunctions, fn ->
        BatchFunctions.validate!(:reducer, MixedReducer)
      end
    end

    test "two batch functions" do
      assert_raise ReducerHasMoreThanOneBatchFunction, fn ->
        BatchFunctions.validate!(:reducer, TwoFoldReducer)
      end
    end

    test "@observes on reduce/3" do
      assert_raise ObservesOnlyOnBatchFunctions, fn ->
        BatchFunctions.validate!(:reducer, ObservesOnReduce)
      end
    end
  end
end
