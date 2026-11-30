# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Projections.ChildrenOrderingTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Projections.Children.Ordering
  alias Cratis.Chronicle.Registration.Coordinator

  alias Cratis.Chronicle.Contracts.Projections.ChildrenOrderingDefinition

  defmodule EntryAdded do
    use Cratis.Chronicle.Events.EventType, id: "children-ordering-entry-added"

    schema do
      field :entry_id, :string
      field :position, :integer
    end
  end

  defmodule Appended do
    use Cratis.Chronicle.ReadModels.ReadModel

    schema do
      field :entries, {:list, :string}
    end

    @impl true
    def define(projection) do
      projection
      |> children(:entries, [identified_by: :entry_id], fn entries ->
        entries
        |> from(EntryAdded, key: :entry_id, set: [entry_id: :entry_id])
      end)
    end
  end

  defmodule Prepended do
    use Cratis.Chronicle.ReadModels.ReadModel

    schema do
      field :entries, {:list, :string}
    end

    @impl true
    def define(projection) do
      projection
      |> children(:entries, [identified_by: :entry_id, prepend: true], fn entries ->
        entries
        |> from(EntryAdded, key: :entry_id, set: [entry_id: :entry_id])
      end)
    end
  end

  defmodule SortedOneLine do
    use Cratis.Chronicle.ReadModels.ReadModel

    schema do
      field :entries, {:list, :string}
    end

    @impl true
    def define(projection) do
      projection
      |> children(:entries,
        from: EntryAdded,
        identified_by: :entry_id,
        order_by: [desc: :position],
        key: :entry_id,
        set: [entry_id: :entry_id, position: :position]
      )
    end
  end

  defp children_definition(module) do
    module
    |> Coordinator.build_projection_definition()
    |> Map.fetch!(:Children)
    |> Map.fetch!("entries")
  end

  test "a collection without ordering options leaves the definition unchanged" do
    assert Map.get(children_definition(Appended), :Ordering) == nil
  end

  test "ordering options are kept with the collection, not the one-line from" do
    assert [{:entries, children_opts, [{:from, EntryAdded, from_opts}]}] =
             SortedOneLine.__chronicle_read_model__(:children)

    assert children_opts == [identified_by: :entry_id, order_by: [desc: :position]]
    refute Keyword.has_key?(from_opts, :order_by)
  end

  test "the options read as the placement the .NET client sends" do
    assert Ordering.from_options([]) == nil
    assert Ordering.from_options(prepend: true) == :prepend
    assert Ordering.from_options(order_by: :position) == {:sorted, "position", :ascending}
    assert Ordering.from_options(order_by: [asc: :position]) == {:sorted, "position", :ascending}

    assert Ordering.from_options(order_by: [desc: :position]) ==
             {:sorted, "position", :descending}
  end

  test "the placement maps onto ChildrenOrderingDefinition fields" do
    assert Ordering.fields(:prepend) == [Placement: :Prepend, SortBy: "", Direction: :Ascending]

    assert Ordering.fields({:sorted, "position", :descending}) ==
             [Placement: :Sorted, SortBy: "position", Direction: :Descending]
  end

  test "prepend sends a ChildrenOrderingDefinition with Prepend placement" do
    assert %ChildrenOrderingDefinition{Placement: :Prepend, SortBy: "", Direction: :Ascending} =
             Map.fetch!(children_definition(Prepended), :Ordering)
  end

  test "order_by sends a ChildrenOrderingDefinition with Sorted placement, SortBy and Direction" do
    assert %ChildrenOrderingDefinition{
             Placement: :Sorted,
             SortBy: "position",
             Direction: :Descending
           } = Map.fetch!(children_definition(SortedOneLine), :Ordering)
  end

  test "the ordering survives encoding to the wire" do
    definition = children_definition(SortedOneLine)
    module = definition.__struct__

    assert %{Ordering: %ChildrenOrderingDefinition{Placement: :Sorted, SortBy: "position"}} =
             definition |> module.encode() |> module.decode()
  end

  test "prepend and order_by together are a compile-time error" do
    assert_raise CompileError, ~r/either prepend: true or order_by/, fn ->
      Code.eval_string("""
      defmodule Cratis.Chronicle.Projections.ChildrenOrderingTest.Conflicting do
        use Cratis.Chronicle.ReadModels.ReadModel
        schema do
          field :entries, {:list, :string}
        end

        @impl true
        def define(projection) do
          projection
          |> children(:entries, [identified_by: :entry_id, prepend: true, order_by: :position], fn entries ->
            entries
            |> from(Cratis.Chronicle.Projections.ChildrenOrderingTest.EntryAdded, key: :entry_id)
          end)
        end
      end
      """)
    end
  end

  test "a malformed order_by is a compile-time error" do
    assert_raise CompileError, ~r/order_by must be a child property/, fn ->
      Code.eval_string("""
      defmodule Cratis.Chronicle.Projections.ChildrenOrderingTest.Malformed do
        use Cratis.Chronicle.ReadModels.ReadModel
        schema do
          field :entries, {:list, :string}
        end

        @impl true
        def define(projection) do
          projection
          |> children(:entries, [identified_by: :entry_id, order_by: [sideways: :position]], fn entries ->
            entries
            |> from(Cratis.Chronicle.Projections.ChildrenOrderingTest.EntryAdded, key: :entry_id)
          end)
        end
      end
      """)
    end
  end

  test "nested collections validate their ordering too" do
    assert_raise CompileError, ~r/children :lines: order_by must be/, fn ->
      Code.eval_string("""
      defmodule Cratis.Chronicle.Projections.ChildrenOrderingTest.NestedMalformed do
        use Cratis.Chronicle.ReadModels.ReadModel
        schema do
          field :entries, {:list, :string}
        end

        @impl true
        def define(projection) do
          projection
          |> children(:entries, [identified_by: :entry_id], fn entries ->
            entries
            |> children(:lines, [identified_by: :line_id, order_by: "position"], fn lines ->
              lines
              |> from(Cratis.Chronicle.Projections.ChildrenOrderingTest.EntryAdded, key: :entry_id)
            end)
          end)
        end
      end
      """)
    end
  end
end
