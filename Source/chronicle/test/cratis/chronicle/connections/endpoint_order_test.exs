# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Connections.EndpointOrderTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Connections.EndpointOrder

  @both [:a, :b]

  describe "the pool of endpoints a pick is made from" do
    test "is every untried endpoint when nothing has dropped" do
      assert EndpointOrder.pool(EndpointOrder.new(), @both) == @both
    end

    test "leaves out the endpoint whose session ended while others remain" do
      order = EndpointOrder.dropped(EndpointOrder.new(), :a)

      assert EndpointOrder.pool(order, @both) == [:b]
    end

    test "has the endpoint whose session ended once it is the only one left" do
      order = EndpointOrder.dropped(EndpointOrder.new(), :a)

      assert EndpointOrder.pool(order, [:a]) == [:a]
    end

    test "has the dropped endpoint again after the others failed in the same attempt" do
      order = EndpointOrder.dropped(EndpointOrder.new(), :a)

      # :b was tried and failed, so only :a is untried.
      assert EndpointOrder.pool(order, [:a]) == [:a]
    end

    test "ignores a drop of an endpoint that is not among the candidates" do
      order = EndpointOrder.dropped(EndpointOrder.new(), :gone)

      assert EndpointOrder.pool(order, @both) == @both
    end

    test "keeps the order of the endpoints it leaves" do
      order = EndpointOrder.dropped(EndpointOrder.new(), :b)

      assert EndpointOrder.pool(order, [:a, :b, :c]) == [:a, :c]
    end

    test "is restricted to the endpoints that may lead, when any of them is untried" do
      assert EndpointOrder.pool(EndpointOrder.new(), [:a, :b, :c], [:b, :c]) == [:b, :c]
    end

    test "is every untried endpoint when none of those that may lead is untried" do
      assert EndpointOrder.pool(EndpointOrder.new(), [:c], [:a, :b]) == [:c]
    end

    test "leaves out the dropped endpoint from those that may lead, too" do
      order = EndpointOrder.dropped(EndpointOrder.new(), :b)

      assert EndpointOrder.pool(order, [:a, :b, :c], [:b, :c]) == [:c]
    end

    test "knows no drop from a nil address" do
      assert EndpointOrder.dropped(EndpointOrder.new(), nil) == EndpointOrder.new()
    end
  end

  describe "an attempt that reached no endpoint" do
    test "leaves the endpoint that failed first for last in the next one" do
      order = EndpointOrder.attempt_failed(EndpointOrder.new(), :a)

      assert EndpointOrder.pool(order, @both) == [:b]
    end

    test "overrides what an earlier drop chose" do
      order =
        EndpointOrder.new()
        |> EndpointOrder.dropped(:a)
        |> EndpointOrder.attempt_failed(:b)

      assert EndpointOrder.pool(order, @both) == [:a]
    end

    test "is forgotten once an endpoint answers" do
      order =
        EndpointOrder.new()
        |> EndpointOrder.attempt_failed(:a)
        |> EndpointOrder.record_leader(:a)
        |> EndpointOrder.attempt_succeeded()

      assert order.last_attempt_reached_no_server == false
      assert order.led == []
    end
  end

  describe "who leads the attempt that follows one that reached no endpoint" do
    test "is anyone, when the previous attempt reached an endpoint" do
      assert {nil, _order} = EndpointOrder.start_attempt(EndpointOrder.new(), @both)
    end

    test "is those that have not led yet" do
      order =
        EndpointOrder.new()
        |> EndpointOrder.attempt_failed(:a)
        |> EndpointOrder.record_leader(:a)

      assert {[:b, :c], _order} = EndpointOrder.start_attempt(order, [:a, :b, :c])
    end

    test "starts the rotation over once every endpoint has led" do
      order =
        EndpointOrder.new()
        |> EndpointOrder.attempt_failed(:a)
        |> EndpointOrder.record_leader(:a)
        |> EndpointOrder.record_leader(:b)

      assert {[:a, :b], order} = EndpointOrder.start_attempt(order, @both)
      assert order.led == []
    end

    test "does not record a leader twice" do
      order =
        EndpointOrder.new()
        |> EndpointOrder.record_leader(:a)
        |> EndpointOrder.record_leader(:a)

      assert order.led == [:a]
    end

    test "does not record a leader that is not there" do
      assert EndpointOrder.record_leader(EndpointOrder.new(), nil) == EndpointOrder.new()
    end

    test "has no say when there are no endpoints" do
      order = EndpointOrder.attempt_failed(EndpointOrder.new(), nil)

      assert {nil, ^order} = EndpointOrder.start_attempt(order, [])
    end

    test "rotates the lead across attempts while none answers" do
      leads =
        Enum.map_reduce(1..6, EndpointOrder.new(), fn _attempt, order ->
          {restricted, order} = EndpointOrder.start_attempt(order, [:a, :b, :c])
          [leader | _] = EndpointOrder.pool(order, [:a, :b, :c], restricted)

          order =
            order
            |> EndpointOrder.attempt_failed(leader)
            |> EndpointOrder.record_leader(leader)

          {leader, order}
        end)
        |> elem(0)

      # Every endpoint leads once before any leads again.
      assert Enum.frequencies(Enum.take(leads, 3)) |> Map.values() == [1, 1, 1]
      assert Enum.frequencies(leads) |> Map.values() == [2, 2, 2]
    end
  end
end
