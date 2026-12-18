# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Upgrade.V5Test do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Upgrade.V5

  defp rewrite(source, opts \\ []), do: source |> V5.rewrite(opts) |> elem(0)

  test "turns defstruct, types: and pii into a schema block, keeping comments" do
    source = """
    defmodule MyApp.Events.OrderPlaced do
      use Cratis.Chronicle.Events.EventType, id: "order-placed", types: [lines: {:list, MyApp.Line}]

      # the customer is personal data
      defstruct customer: "", total: 0, lines: [], placed_at: nil, status: :new

      pii :customer, "Customer name"
    end
    """

    assert rewrite(source) == """
           defmodule MyApp.Events.OrderPlaced do
             use Cratis.Chronicle.Events.EventType

             # the customer is personal data
             schema do
               field :customer, :string, pii: "Customer name"
               field :total, :integer
               field :lines, {:list, MyApp.Line}
               field :placed_at, :string, default: nil
               field :status, :string, default: :new
             end

           end
           """
  end

  test "pins the legacy id of a read model" do
    source = """
    defmodule MyApp.Listing.Model do
      use Cratis.Chronicle.ReadModels.ReadModel
      defstruct [:kind]
    end
    """

    assert rewrite(source) =~ ~s(use Cratis.Chronicle.ReadModels.ReadModel, id: "Model")
    assert rewrite(source, pin_ids: false) =~ "use Cratis.Chronicle.ReadModels.ReadModel\n"
  end

  for {label, body, handles, observes} <- [
        {"a use with no declarations", "use Cratis.Chronicle.Reactors.Reactor", "(none declared)",
         "(none declared)"},
        {"an alias without a use", "alias Cratis.Chronicle.Reducers.{Reducer}", "(none declared)",
         "(none declared)"},
        {"an alias rebound between an attribute and a clause",
         """
         use Cratis.Chronicle.Reactors.Reactor
         alias MyApp.Shipping.OrderPlaced, as: Event
         @handles Event
         alias MyApp.Billing.OrderPlaced, as: Event
         def handle(%Event{}, _context), do: :ok
         """, "Event", "(none declared)"},
        {"__MODULE__ and a catch-all",
         """
         use Cratis.Chronicle.Reactors.Reactor
         @handles __MODULE__.A
         def handle(event, _context), do: event
         """, "__MODULE__.A", "(none declared)"},
        {"conditional clauses before use",
         """
         if true do
           @handles MyApp.A
           def handle(%MyApp.B{}, _context), do: :ok
         end
         use Cratis.Chronicle.Reactors.Reactor
         """, "MyApp.A", "(none declared)"},
        {"observes without handles",
         """
         @observes [ MyApp.A , MyApp.B ]
         """, "(none declared)", "[ MyApp.A , MyApp.B ]"},
        {"a catch-all with existing bindings",
         """
         use Cratis.Chronicle.Reducers.Reducer, model: MyApp.Model
         @handles MyApp.A
         def reduce(_event, event_type, _context), do: {_event, event_type}
         """, "MyApp.A", "(none declared)"}
      ] do
    test "keeps observer bytes and reports source values for #{label}" do
      source = "defmodule MyApp.Observer do\n" <> unquote(body) <> "\nend\n"

      assert {^source, [notice]} = V5.rewrite(source)
      assert notice =~ "MyApp.Observer"
      assert notice =~ "@handles: " <> unquote(handles)
      assert notice =~ "@observes: " <> unquote(observes)
      assert notice =~ "review the 5.0 inferred subscription by hand"
    end
  end

  for {label, tail} <- [
        {"an attribute", "def handle(%MyApp.A{}, _context), do: :ok\n@handles MyApp.A; end\n"},
        {"a clause", "@handles MyApp.A\ndef handle(event, _context), do: event; end\n"}
      ] do
    test "keeps the module end sharing a line with #{label}" do
      source = "defmodule MyApp.Tail do\nuse Cratis.Chronicle.Reactors.Reactor\n" <> unquote(tail)
      assert {^source, [notice]} = V5.rewrite(source)
      assert notice =~ "MyApp.Tail"
      assert notice =~ "@handles: MyApp.A"
    end
  end

  test "keeps the whole file and reports each observer's own values" do
    source = """
    defmodule MyApp.Event do
      use Cratis.Chronicle.Events.EventType
      defstruct total: 0
    end

    defmodule MyApp.Reducer do
      use Cratis.Chronicle.Reducers.Reducer, model: MyApp.Model
      @handles MyApp.Event
      @handles Events.Other

      defmodule __MODULE__.Child do
        use Cratis.Chronicle.Reactors.Reactor
        @observes [ __MODULE__.A, Events.B ]
      end
    end
    """

    assert {^source, [reducer, child]} = V5.rewrite(source)
    assert reducer =~ "MyApp.Reducer"
    assert reducer =~ "@handles: MyApp.Event, Events.Other"
    assert reducer =~ "@observes: (none declared)"
    assert child =~ "__MODULE__.Child"
    assert child =~ "@handles: (none declared)"
    assert child =~ "@observes: [ __MODULE__.A, Events.B ]"
  end

  test "keeps an observer using an alias inherited from its enclosing module" do
    source = """
    defmodule MyApp.Outer do
      alias Cratis.Chronicle.Reactors.Reactor, as: Observer

      defmodule Inner do
        use Observer
        def handle(%MyApp.A{}, _context), do: :ok
        def handle(%MyApp.B{}, _context), do: :ok
      end
    end
    """

    assert {^source, notices} = V5.rewrite(source)
    assert [inner] = Enum.filter(notices, &String.contains?(&1, "Inner"))
    assert inner =~ "@handles: (none declared)"
  end

  test "holds a macro-generated declaration without inferring the subscription" do
    source = """
    defmodule MyApp.Observer do
      use MyApp.ObserverSetup
      require MyApp.Setup
      MyApp.Setup.handles_only_a()
      def handle(%MyApp.A{}, _context), do: :ok
      def handle(%MyApp.B{}, _context), do: :ok
    end

    defmodule MyApp.Setup do
      defmacro handles_only_a do
        quote do
          Module.put_attribute(__MODULE__, :handles, MyApp.A)
        end
      end
    end

    defmodule MyApp.Event do
      use Cratis.Chronicle.Events.EventType
      defstruct value: 0
    end
    """

    assert {^source, notices} = V5.rewrite(source)
    assert [observer] = Enum.filter(notices, &String.contains?(&1, "MyApp.Observer"))
    assert observer =~ "@handles: (none declared)"
    assert observer =~ "review the 5.0 inferred subscription by hand"
  end

  test "turns projection macros into a define/1 pipeline" do
    source = """
    defmodule MyApp.Projections.Basket do
      use Cratis.Chronicle.Projections.Projection, model: MyApp.Basket, id: "basket"

      from MyApp.BasketCreated, set: [basket_id: :event_source_id]

      children :items, identified_by: :item_id do
        from MyApp.ItemAdded, key: :item_id
      end

      removed_with MyApp.BasketDiscarded
    end
    """

    # Removed statements can leave blank lines behind, which mix format collapses.
    assert source |> rewrite() |> String.replace(~r/\n{3,}/, "\n\n") == """
           defmodule MyApp.Projections.Basket do
             use Cratis.Chronicle.Projections.Projection, model: MyApp.Basket, id: "basket"

             @impl true
             def define(projection) do
               projection
               |> from(MyApp.BasketCreated, set: [basket_id: :event_source_id])
               |> children(:items, [identified_by: :item_id], fn items ->
                 items
                 |> from(MyApp.ItemAdded, key: :item_id)
               end)
               |> removed_with(MyApp.BasketDiscarded)
             end

           end
           """
  end

  test "reports a field whose type it cannot read" do
    source = """
    defmodule MyApp.Events.Tagged do
      use Cratis.Chronicle.Events.EventType
      defstruct tags: @default_tags
    end
    """

    assert {_, [notice]} = V5.rewrite(source)
    assert notice =~ "MyApp.Events.Tagged.tags"
  end
end
