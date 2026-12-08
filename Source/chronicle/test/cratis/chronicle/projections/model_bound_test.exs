# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Projections.ModelBoundTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Events.EventContext
  alias Cratis.Chronicle.Identity
  alias Cratis.Chronicle.Registration.Coordinator
  alias Cratis.Chronicle.Testing.Projections

  defmodule OrderPlaced do
    use Cratis.Chronicle.Events.EventType, id: "mb-order-placed"

    schema do
      field :reference, :string
      field :deposit, :integer
    end
  end

  defmodule OrderShipped do
    use Cratis.Chronicle.Events.EventType, id: "mb-order-shipped"

    schema do
      field :carrier, :string
    end
  end

  defmodule OrderHeld do
    use Cratis.Chronicle.Events.EventType, id: "mb-order-held"

    schema do
      field :reason, :string
    end
  end

  defmodule OrderReleased do
    use Cratis.Chronicle.Events.EventType, id: "mb-order-released"

    schema do
    end
  end

  defmodule OrderCancelled do
    use Cratis.Chronicle.Events.EventType, id: "mb-order-cancelled"

    schema do
    end
  end

  defmodule AmountCharged do
    use Cratis.Chronicle.Events.EventType, id: "mb-amount-charged"

    schema do
      field :amount, :integer
    end
  end

  defmodule AmountRefunded do
    use Cratis.Chronicle.Events.EventType, id: "mb-amount-refunded"

    schema do
      field :amount, :integer
    end
  end

  defmodule ReferenceChanged do
    use Cratis.Chronicle.Events.EventType, id: "mb-reference-changed"

    schema do
      field :new_reference, :string
    end
  end

  defmodule LineAdded do
    use Cratis.Chronicle.Events.EventType, id: "mb-line-added"

    schema do
      field :order_id, :string
      field :line_id, :string
      field :quantity, :integer
    end
  end

  defmodule LineChanged do
    use Cratis.Chronicle.Events.EventType, id: "mb-line-changed"

    schema do
      field :order_id, :string
      field :line_id, :string
      field :quantity, :integer
    end
  end

  defmodule LineRemoved do
    use Cratis.Chronicle.Events.EventType, id: "mb-line-removed"

    schema do
      field :order_id, :string
      field :line_id, :string
    end
  end

  defmodule CustomerRegistered do
    use Cratis.Chronicle.Events.EventType, id: "mb-customer-registered"

    schema do
      field :name, :string
    end
  end

  defmodule Line do
    use Cratis.Chronicle.Schema

    from_event(LineChanged, key: :line_id, parent_key: :order_id)

    schema do
      field :line_id, :string
      field :quantity, :integer
      field :changes, :integer, count: LineChanged
    end
  end

  defmodule Order do
    use Cratis.Chronicle.ReadModels.ReadModel

    from_event(OrderPlaced)
    from_event(OrderShipped)
    removed_with_event(OrderCancelled)

    schema do
      field :id, :string, set_from_event_source_id: OrderPlaced

      field :reference, :string,
        set_from: [{OrderPlaced, set_once: true}, {ReferenceChanged, :new_reference}]

      field :placed_at, :datetime, set_from_context: {OrderPlaced, :occurred}
      field :status, :string, set_value: [{OrderPlaced, "open"}, {OrderCancelled, "cancelled"}]

      field :hold_reason, :string,
        default: nil,
        set_from: {OrderHeld, :reason},
        clear_with: OrderReleased

      field :times_held, :integer, count: OrderHeld

      field :charged, :integer,
        add_from: {AmountCharged, :amount},
        subtract_from: {AmountRefunded, :amount}

      field :last_changed, :datetime, from_every: [context: :occurred]
      field :placed_by, :string, set_from_context: {OrderPlaced, :caused_by}

      field :lines, {:list, Line},
        children_from: {LineAdded, key: :line_id, parent_key: :order_id},
        removed_with: {LineRemoved, key: :line_id, parent_key: :order_id}
    end
  end

  defmodule Customer do
    use Cratis.Chronicle.ReadModels.ReadModel

    from_event(OrderPlaced)

    schema do
      field :customer_id, :string, set_from: {OrderPlaced, :reference}
      field :customer_name, :string, join: {CustomerRegistered, on: :customer_id, property: :name}
    end
  end

  defp context(sequence \\ 0) do
    %EventContext{
      sequence_number: sequence,
      occurred: ~U[2026-03-01 12:00:00Z],
      caused_by: Identity.new("sub", "Alice"),
      event_type: %{id: "x", generation: 1}
    }
  end

  defp project(events) do
    events
    |> Enum.with_index()
    |> Enum.reduce(nil, fn {event, sequence}, instance ->
      case Projections.apply_event(Order, instance, event, "o-1", context(sequence)) do
        {:ok, next} -> next
        :removed -> nil
      end
    end)
  end

  describe "the definition a type and its fields declare" do
    setup do
      %{from: Map.new(Order.__chronicle_read_model__(:from))}
    end

    test "has one mapping per event", %{from: from} do
      assert Order.__chronicle_read_model__(:from) |> Enum.map(&elem(&1, 0)) |> Enum.sort() ==
               Enum.sort([
                 OrderCancelled,
                 OrderPlaced,
                 OrderShipped,
                 OrderHeld,
                 OrderReleased,
                 ReferenceChanged,
                 AmountCharged,
                 AmountRefunded
               ])

      assert Map.keys(from) |> length() == 8
    end

    test "maps what a field says", %{from: from} do
      assert from[OrderPlaced][:set_once] == [reference: :reference]
      assert from[OrderPlaced][:set] |> Keyword.get(:status) == {:value, "open"}
      assert from[OrderPlaced][:set] |> Keyword.get(:placed_at) == :occurred
      assert from[OrderPlaced][:set] |> Keyword.get(:id) == :event_source_id
      assert from[OrderHeld][:set] == [hold_reason: :reason]
      assert from[OrderHeld][:count] == [:times_held]
      assert from[OrderReleased][:clear] == [:hold_reason]
      assert from[ReferenceChanged][:set] == [reference: :new_reference]
      assert from[AmountCharged][:add] == [charged: :amount]
      assert from[AmountRefunded][:subtract] == [charged: :amount]
    end

    test "removes with the type's events" do
      assert Order.__chronicle_read_model__(:removed_with) |> Enum.map(&elem(&1, 0)) == [
               OrderCancelled
             ]
    end

    test "joins through the property that holds the other source's id" do
      assert [{CustomerRegistered, opts}] = Customer.__chronicle_read_model__(:join)
      assert opts[:on] == :customer_id
      assert opts[:set] == [customer_name: :name]
    end

    test "maps every event" do
      assert [[set: [last_changed: :occurred]]] = Order.__chronicle_read_model__(:from_every)
    end

    test "declares a child collection with the child type's own mappings" do
      assert [{:lines, options, declarations}] = Order.__chronicle_read_model__(:children)
      assert options[:identified_by] == :line_id

      assert {:from, LineAdded, opts} = List.keyfind(declarations, LineAdded, 1)
      assert opts[:key] == :line_id
      assert opts[:parent_key] == :order_id
      assert opts[:set] == [line_id: :line_id]

      assert {:from, LineChanged, opts} = List.keyfind(declarations, LineChanged, 1)
      assert opts[:count] == [:changes]
      assert opts[:parent_key] == :order_id

      assert [{:removed_with, LineRemoved, _}] =
               Enum.filter(declarations, &match?({:removed_with, _, _}, &1))
    end

    test "builds the kernel's definition" do
      definition = Coordinator.build_projection_definition(Order)

      assert length(Map.fetch!(definition, :From)) == 8
      assert Map.has_key?(Map.fetch!(definition, :Children), "lines")
    end
  end

  describe "projecting events" do
    test "follows the declarations" do
      order =
        project([
          %OrderPlaced{reference: "R-1", deposit: 5},
          %OrderHeld{reason: "fraud check"},
          %OrderHeld{reason: "address"},
          %AmountCharged{amount: 100},
          %AmountRefunded{amount: 30},
          %ReferenceChanged{new_reference: "R-2"}
        ])

      assert order.id == "o-1"
      assert order.reference == "R-2"
      assert order.status == "open"
      assert order.placed_at == ~U[2026-03-01 12:00:00Z]
      assert order.hold_reason == "address"
      assert order.times_held == 2
      assert order.charged == 70
      assert order.last_changed == ~U[2026-03-01 12:00:00Z]
      assert order.placed_by == "Alice"
    end

    test "a set once value keeps the first" do
      assert project([%OrderPlaced{reference: "R-1"}, %OrderPlaced{reference: "R-9"}]).reference ==
               "R-1"
    end

    test "clears a field" do
      order = project([%OrderPlaced{}, %OrderHeld{reason: "x"}, %OrderReleased{}])

      assert order.hold_reason == nil
    end

    test "removes the instance" do
      assert project([%OrderPlaced{}, %OrderCancelled{}]) == nil
    end

    test "keeps children" do
      order =
        project([
          %OrderPlaced{},
          %LineAdded{order_id: "o-1", line_id: "l-1", quantity: 2},
          %LineAdded{order_id: "o-1", line_id: "l-2", quantity: 1},
          %LineChanged{order_id: "o-1", line_id: "l-1", quantity: 5},
          %LineRemoved{order_id: "o-1", line_id: "l-2"}
        ])

      assert [%Line{line_id: "l-1", quantity: 5, changes: 1}] = order.lines
    end
  end

  describe "variants and AutoMap on the type" do
    defmodule Stage do
    end

    defmodule OpenOrder do
      use Cratis.Chronicle.ReadModels.ReadModel, no_auto_map: true

      variant_of_identity(Stage, key: :id)
      enters_on_event(OrderPlaced)
      from_event(OrderPlaced)

      schema do
        field :id, :string, set_from_event_source_id: OrderPlaced
        field :reference, :string
      end
    end

    test "declares a variant and its entering event" do
      assert OpenOrder.__chronicle_read_model__(:variant_identity) == Stage
      assert OpenOrder.__chronicle_read_model__(:variant_key) == :id
      assert [{OrderPlaced, _}] = OpenOrder.__chronicle_read_model__(:enters_on)
    end

    test "turns AutoMap off for the read model" do
      assert {:disabled, _} = OpenOrder.__chronicle_read_model__(:no_auto_map)
    end
  end

  describe "mixing with define/1" do
    defmodule Mixed do
      use Cratis.Chronicle.ReadModels.ReadModel

      schema do
        field :name, :string, set_from: {CustomerRegistered, :name}
        field :seen, :integer, count: CustomerRegistered
        field :note, :string
      end

      @impl true
      def define(projection) do
        from(projection, CustomerRegistered, set: [note: {:value, "registered"}])
      end
    end

    test "adds to the mapping of the same event" do
      assert [{CustomerRegistered, opts}] = Mixed.__chronicle_read_model__(:from)
      assert Enum.sort(Keyword.keys(opts)) == [:count, :set]
      assert opts[:set] |> Keyword.keys() |> Enum.sort() == [:name, :note]
    end
  end

  describe "a mistake" do
    test "an unknown event mapping option is refused" do
      assert_raise ArgumentError, ~r/unknown field options/, fn ->
        Code.compile_string("""
        defmodule Cratis.Chronicle.Projections.ModelBoundTest.Bad do
          use Cratis.Chronicle.ReadModels.ReadModel
          schema do
            field :a, :string, set_form: Foo
          end
        end
        """)
      end
    end

    test "the same property mapped twice from one event is refused when the module compiles" do
      assert_raise CompileError, ~r/already been defined/, fn ->
        Code.compile_string("""
        defmodule Cratis.Chronicle.Projections.ModelBoundTest.Twice do
          use Cratis.Chronicle.ReadModels.ReadModel
          schema do
            field :a, :string, set_from: Cratis.Chronicle.Projections.ModelBoundTest.OrderPlaced, set_value: {Cratis.Chronicle.Projections.ModelBoundTest.OrderPlaced, "x"}
          end
        end
        """)
      end
    end

    test "a field a collection needs an identity for is refused" do
      assert_raise CompileError, ~r/identifies/, fn ->
        Code.compile_string("""
        defmodule Cratis.Chronicle.Projections.ModelBoundTest.Orphan do
          use Cratis.Chronicle.Schema
          schema do
            field :thing, :string
          end
        end

        defmodule Cratis.Chronicle.Projections.ModelBoundTest.Parent do
          use Cratis.Chronicle.ReadModels.ReadModel
          schema do
            field :items, {:list, Cratis.Chronicle.Projections.ModelBoundTest.Orphan},
              children_from: Cratis.Chronicle.Projections.ModelBoundTest.LineAdded
          end
        end
        """)
      end
    end
  end
end
