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

  test "pins a 4.x derived observer and read model id, and keeps an explicit one" do
    source = """
    defmodule MyApp.Spectrum.Forward do
      use Cratis.Chronicle.Reactors.Reactor
    end

    defmodule MyApp.Listing.Model do
      use Cratis.Chronicle.ReadModels.ReadModel
      defstruct [:kind]
    end

    defmodule MyApp.Listing.ModelReducer do
      use Cratis.Chronicle.Reducers.Reducer, model: MyApp.Listing.Model, id: "ModelReducer"

      @handles MyApp.ModelDefined

      def reduce(%MyApp.ModelDefined{}, model, _context), do: model
    end
    """

    output = rewrite(source)

    assert output =~
             ~s(use Cratis.Chronicle.Reactors.Reactor, id: "Elixir.MyApp.Spectrum.Forward")

    assert output =~ ~s(use Cratis.Chronicle.ReadModels.ReadModel, id: "Model")
    assert output =~ ~s(id: "ModelReducer")
    refute output =~ "@handles"
  end

  test "pins the full name of a nested module, and reads a use through an alias" do
    source = """
    defmodule MyApp.Reactors do
      defmodule Notifier do
        alias Cratis.Chronicle.Reactors.Reactor
        use Reactor
      end
    end
    """

    assert rewrite(source) =~ ~s(use Reactor, id: "Elixir.MyApp.Reactors.Notifier")
  end

  test "matches @handles to clauses by their full alias, not their last segment" do
    source = """
    defmodule MyApp.Shipper do
      use Cratis.Chronicle.Reactors.Reactor, id: "shipper"

      alias MyApp.Shipping.OrderPlaced

      @handles MyApp.Billing.OrderPlaced

      def handle(%OrderPlaced{}, _context), do: :ok
      def handle(event_type, _context), do: event_type
    end
    """

    output = rewrite(source)

    refute output =~ "@handles"

    assert output =~
             "def handle(%handled_type{} = event_type, _context) when handled_type in " <>
               "[MyApp.Billing.OrderPlaced]"
  end

  test "drops an explicit id equal to the derived one" do
    source = """
    defmodule MyApp.Spectrum.Forward do
      use Cratis.Chronicle.Reactors.Reactor, id: "my-app-spectrum-forward"
    end
    """

    assert rewrite(source) =~ "use Cratis.Chronicle.Reactors.Reactor\n"
  end

  test "leaves ids alone without pin_ids" do
    source = """
    defmodule MyApp.Spectrum.Forward do
      use Cratis.Chronicle.Reactors.Reactor
    end
    """

    assert rewrite(source, pin_ids: false) == source
  end

  test "gives a catch-all clause the events @handles declared" do
    source = """
    defmodule MyApp.ModelReducer do
      use Cratis.Chronicle.Reducers.Reducer, model: MyApp.Model, id: "model"

      @handles MyApp.ModelDefined
      @handles MyApp.SlotAdded

      def reduce(%MyApp.ModelDefined{}, _model, _context), do: %MyApp.Model{}
      def reduce(event, model, _context) when is_map(model), do: MyApp.evolve(event, model)
    end
    """

    assert {output, []} = V5.rewrite(source)
    refute output =~ "@handles"

    assert output =~
             "def reduce(%event_type{} = event, model, _context) when (is_map(model)) and " <>
               "event_type in [MyApp.ModelDefined, MyApp.SlotAdded]"
  end

  test "keeps an @handles no clause matches, with a notice" do
    source = """
    defmodule MyApp.Notifier do
      use Cratis.Chronicle.Reactors.Reactor, id: "notifier"

      @handles MyApp.BookReturned

      def handle(%MyApp.Other{}, _context), do: :ok
    end
    """

    assert {output, [notice]} = V5.rewrite(source)
    assert output =~ "@handles MyApp.BookReturned"
    assert notice =~ "no handle/2 or reduce/3 clause matches"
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
