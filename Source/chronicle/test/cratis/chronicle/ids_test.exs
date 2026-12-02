# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.IdsTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Ids

  doctest Cratis.Chronicle.Ids

  describe "derive/3" do
    test "an event type takes its last segment, kebab-cased" do
      assert Ids.derive(MyApp.Models.Create.ModelDefined, :event_type) == "model-defined"
    end

    test "an observer takes its full path, so generic names do not collide" do
      assert Ids.derive(MyApp.Models.Spectrum.Forward, :reactor) ==
               "my-app-models-spectrum-forward"

      assert Ids.derive(MyApp.Naming.Spectrum.Forward, :reactor) ==
               "my-app-naming-spectrum-forward"
    end

    test "keeps an acronym as one word" do
      assert Ids.derive(MyApp.HTTPRequestSent, :event_type) == "http-request-sent"
    end

    test "honors the snake and pascal styles" do
      assert Ids.derive(MyApp.Listing.SchemaEntries, :read_model, :snake) == "schema_entries"
      assert Ids.derive(MyApp.Listing.SchemaEntries, :read_model, :pascal) == "SchemaEntries"
    end
  end

  describe "legacy/2" do
    test "gives the 4.x defaults an upgrade pins" do
      assert Ids.legacy(MyApp.Forward, :reactor) == "Elixir.MyApp.Forward"
      assert Ids.legacy(MyApp.Listing.Model, :read_model) == "Model"
      assert Ids.legacy(MyApp.ModelDefined, :event_type) == nil
    end
  end

  describe "check_unique!/1" do
    defmodule Billing.Created do
      use Cratis.Chronicle.Events.EventType
      schema(do: field(:amount, :integer))
    end

    defmodule Orders.Created do
      use Cratis.Chronicle.Events.EventType
      schema(do: field(:amount, :integer))
    end

    defmodule PinnedCreated do
      use Cratis.Chronicle.Events.EventType, id: "created"
      schema(do: field(:amount, :integer))
    end

    test "refuses two event types that derive the same id" do
      assert_raise ArgumentError, ~r/same id "created"/, fn ->
        Ids.check_unique!(event_types: [Billing.Created, Orders.Created])
      end
    end

    test "leaves an id given explicitly to the event type's own generations and owners" do
      assert :ok = Ids.check_unique!(event_types: [Billing.Created, PinnedCreated])
    end
  end

  describe "an event type without an id" do
    defmodule AccountOpened do
      use Cratis.Chronicle.Events.EventType

      schema do
        field :owner, :string
      end
    end

    test "registers under its derived id" do
      assert AccountOpened.__chronicle_event_type__(:id) == "account-opened"
      assert AccountOpened.__chronicle_event_type__(:id_source) == :derived
    end
  end
end
