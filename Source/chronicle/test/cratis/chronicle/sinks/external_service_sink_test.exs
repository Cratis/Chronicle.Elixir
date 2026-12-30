# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Sinks.ExternalServiceSinkTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Contracts.ReadModels.SinkDefinition
  alias Cratis.Chronicle.Registration.Coordinator
  alias Cratis.Chronicle.Sinks.{ExternalServiceSink, WellKnownSinkTypes}

  defmodule Registered do
    use Cratis.Chronicle.Events.EventType, id: "external-service-sink-test-registered"

    schema do
      field :name, :string, default: nil
    end
  end

  defmodule Customer do
    use Cratis.Chronicle.ReadModels.ReadModel,
      external_service_sink: [
        service: "CustomersApi",
        upsert: "PutCustomer",
        remove: "DeleteCustomer",
        read: "GetCustomer",
        replay: :disallowed
      ]

    schema do
      field :id, :string, default: nil
      field :name, :string, default: nil
    end

    @impl true
    def define(projection) do
      projection |> from(Registered, set: [id: :event_source_id, name: :name])
    end
  end

  defmodule Plain do
    use Cratis.Chronicle.ReadModels.ReadModel

    schema do
      field :id, :string, default: nil
    end

    @impl true
    def define(projection) do
      projection |> from(Registered, set: [id: :event_source_id])
    end
  end

  defmodule CustomerProjection do
    use Cratis.Chronicle.Projections.Projection, model: Customer

    @impl true
    def define(projection), do: projection |> from(Registered, set: [name: :name])
  end

  defmodule CustomerReducer do
    use Cratis.Chronicle.Reducers.Reducer, model: Customer

    @impl true
    def reduce(%Registered{name: name}, _model, _context), do: %Customer{name: name}
  end

  defp state(overrides) do
    Map.merge(
      %{
        read_models: [],
        reducers: [],
        projections: [],
        graphs: [],
        default_sink_type_id: "MongoDB",
        default_graph_sink_type_id: "Neo4j"
      },
      Map.new(overrides)
    )
  end

  defp sink_of(definitions, model_id \\ nil) do
    definitions
    |> Enum.filter(&(model_id == nil or &1."ContainerName" == model_id))
    |> Enum.map(& &1."Sink")
  end

  describe "new/1" do
    test "defaults replay to derived and leaves remove out" do
      sink = ExternalServiceSink.new(service: "Api", upsert: "Put", read: "Get")
      assert {sink.replay, sink.remove} == {:derived, nil}
    end

    test "accepts none, and disallowed as its older name" do
      for replay <- [:none, :disallowed] do
        sink = ExternalServiceSink.new(service: "Api", upsert: "Put", read: "Get", replay: replay)
        assert sink.replay == :none
      end
    end

    test "returns an existing sink unchanged" do
      sink = ExternalServiceSink.new(service: "Api", upsert: "Put", read: "Get")
      assert ExternalServiceSink.new(sink) == sink
    end

    test "refuses a missing service, upsert and read" do
      for missing <- [:service, :upsert, :read] do
        opts = [service: "Api", upsert: "Put", read: "Get"] |> Keyword.delete(missing)
        assert_raise ArgumentError, ~r/needs :#{missing}/, fn -> ExternalServiceSink.new(opts) end
      end
    end

    test "refuses a blank name" do
      assert_raise ArgumentError, ~r/:upsert.*blank/, fn ->
        ExternalServiceSink.new(service: "Api", upsert: " ", read: "Get")
      end
    end

    test "refuses a replay it does not know" do
      assert_raise ArgumentError, ~r/:derived.*:allowed or :none/, fn ->
        ExternalServiceSink.new(service: "Api", upsert: "Put", read: "Get", replay: :sometimes)
      end
    end

    test "refuses an option it does not know" do
      assert_raise ArgumentError, ~r/unknown external service sink option/, fn ->
        ExternalServiceSink.new(service: "Api", upsert: "Put", read: "Get", route: "/x")
      end
    end
  end

  describe "to_proto/1" do
    test "carries the sink type and the service with its operations" do
      sink = ExternalServiceSink.new(service: "Api", upsert: "Put", remove: "Del", read: "Get")

      proto =
        sink
        |> ExternalServiceSink.to_proto()
        |> SinkDefinition.encode()
        |> SinkDefinition.decode()

      config = proto."ExternalService"

      assert proto."TypeId" == "ExternalService"

      assert {config."Service", config."Upsert", config."Remove", config."Read", config."Replay"} ==
               {"Api", "Put", "Del", "Get", :Derived}
    end

    test "sends an empty remove when there is none, so removals are refused" do
      sink = ExternalServiceSink.new(service: "Api", upsert: "Put", read: "Get")
      assert ExternalServiceSink.to_proto(sink)."ExternalService"."Remove" == ""
    end

    test "sends the replay that is not stated as derived, never as allowed" do
      sink = ExternalServiceSink.new(service: "Api", upsert: "Put", read: "Get")
      assert ExternalServiceSink.to_proto(sink)."ExternalService"."Replay" == :Derived
    end

    test "sends replay allowed when it is stated" do
      sink = ExternalServiceSink.new(service: "Api", upsert: "Put", read: "Get", replay: :allowed)
      assert ExternalServiceSink.to_proto(sink)."ExternalService"."Replay" == :Allowed
    end

    for replay <- [:none, :disallowed] do
      test "sends replay #{replay} as the wire value of none" do
        sink =
          ExternalServiceSink.new(
            service: "Api",
            upsert: "Put",
            read: "Get",
            replay: unquote(replay)
          )

        assert ExternalServiceSink.to_proto(sink)."ExternalService"."Replay" == :Disallowed
      end
    end
  end

  describe "well known sink type" do
    test "is ExternalService" do
      assert WellKnownSinkTypes.external_service() == "ExternalService"
    end

    test "is not a default sink type" do
      assert_raise ArgumentError, fn -> WellKnownSinkTypes.resolve(:external_service) end
    end
  end

  describe "a read model declaring the sink" do
    test "is registered with it when it has a projection" do
      [sink] =
        [read_models: [Customer]] |> state() |> Coordinator.read_model_definitions() |> sink_of()

      assert sink."TypeId" == "ExternalService"

      assert {sink."ExternalService"."Service", sink."ExternalService"."Replay"} ==
               {"CustomersApi", :Disallowed}

      assert {sink."ExternalService"."Upsert", sink."ExternalService"."Remove",
              sink."ExternalService"."Read"} ==
               {"PutCustomer", "DeleteCustomer", "GetCustomer"}
    end

    test "is registered with it for its declarative projection" do
      [sink] =
        [projections: [CustomerProjection]]
        |> state()
        |> Coordinator.read_model_definitions()
        |> sink_of()

      assert {sink."TypeId", sink."ExternalService"."Service"} ==
               {"ExternalService", "CustomersApi"}
    end

    test "is registered with it for its reducer" do
      [sink] =
        [reducers: [CustomerReducer]]
        |> state()
        |> Coordinator.read_model_definitions()
        |> sink_of()

      assert {sink."TypeId", sink."ExternalService"."Upsert"} ==
               {"ExternalService", "PutCustomer"}
    end

    test "leaves the other read models on the default sink" do
      [sink] =
        state(read_models: [Plain], default_sink_type_id: "SQL")
        |> Coordinator.read_model_definitions()
        |> sink_of()

      assert {sink."TypeId", sink."ExternalService"} == {"SQL", nil}
    end

    test "is not confused with the default sink when both are used" do
      definitions = Coordinator.read_model_definitions(state(read_models: [Customer, Plain]))

      assert definitions |> sink_of() |> Enum.map(& &1."TypeId") |> Enum.sort() == [
               "ExternalService",
               "MongoDB"
             ]
    end

    test "reports the sink on the read model" do
      assert %ExternalServiceSink{service: "CustomersApi", replay: :none} =
               Customer.__chronicle_read_model__(:external_service_sink)

      assert Plain.__chronicle_read_model__(:external_service_sink) == nil
    end
  end

  describe "writing to further services" do
    defp then_of(sink) do
      sink |> ExternalServiceSink.to_proto() |> Map.fetch!(:ExternalService) |> Map.fetch!(:Then)
    end

    test "keeps them in order and carries them on the wire" do
      sink =
        ExternalServiceSink.new(
          service: "Directory",
          upsert: "PutUser",
          read: "GetUser",
          then: [
            [service: "Mailbox", upsert: "PutMailbox", read: "GetMailbox"],
            [
              service: "Groups",
              upsert: "PutMembership",
              read: "GetMembership",
              remove: "DeleteMembership"
            ]
          ]
        )

      then = then_of(sink)
      assert Enum.map(then, & &1."Service") == ["Mailbox", "Groups"]
      assert Enum.map(then, & &1."Remove") == ["", "DeleteMembership"]
    end

    test "has none by default" do
      sink = ExternalServiceSink.new(service: "A", upsert: "P", read: "G")
      assert then_of(sink) == []
    end

    test "refuses an incomplete or repeated service" do
      base = [service: "A", upsert: "P", read: "G"]

      assert_raise ArgumentError, ~r/needs :read/, fn ->
        ExternalServiceSink.new(base ++ [then: [[service: "B", upsert: "P"]]])
      end

      assert_raise ArgumentError, ~r/more than once/, fn ->
        ExternalServiceSink.new(base ++ [then: [[service: "A", upsert: "P", read: "G"]]])
      end
    end
  end

  describe "declaring the sink on a passive read model" do
    test "is refused" do
      assert_raise ArgumentError, ~r/passive and cannot have an external service sink/, fn ->
        Code.compile_string("""
        defmodule Cratis.Chronicle.Sinks.ExternalServiceSinkTest.PassiveWithSink do
          use Cratis.Chronicle.ReadModels.ReadModel,
            passive: true,
            external_service_sink: [service: "Api", upsert: "Put", read: "Get"]

          schema do
            field :id, :string, default: nil
          end
        end
        """)
      end
    end
  end
end
