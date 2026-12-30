# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

# Round trip against a real kernel for read models stored in an external HTTP service. The service is a
# local test server (test/support/http_external_service.exs) the kernel reaches on the host; see
# docker-compose.integration.yml for how the kernel resolves `host.docker.internal`.
#
# The idempotency specs (derived replay, the refusal of replay allowed over a write that is not idempotent) need a kernel
# and contracts from the release that brought per-operation idempotency. Before that release is pinned (the
# cratis_chronicle_contracts requirement in mix.exs, its entry in mix.lock and the kernel image in
# docker-compose.integration.yml), run them against a kernel built from the Chronicle checkout and its contracts:
# generate them with Source/Clients/Elixir/generate-protos.sh, point the dependency at that directory with
# `path:, override: true`, start the kernel on another port and set CHRONICLE_INTEGRATION_CONNECTION_STRING and,
# for a kernel that runs on the host, CHRONICLE_INTEGRATION_HOST_ADDRESS=localhost (with that host in the kernel's
# ExternalServices:AllowedHosts).
#
# There is no gRPC counterpart: the gRPC dependency of this client is client-only, so there is no
# server to stand in for a gRPC external service.
defmodule Cratis.Chronicle.Integration.ExternalServiceSinkTest do
  use ExUnit.Case, async: false

  @moduletag :integration

  alias Cratis.Chronicle.Contracts.Observation.{
    GetReplayableObserversForEventTypesRequest,
    Observers
  }

  alias Cratis.Chronicle.EventSequences.EventLog
  alias Cratis.Chronicle.ExternalServices.DefinitionBuilder
  alias Cratis.Chronicle.Testing.HttpExternalService

  defmodule CustomerRegistered do
    use Cratis.Chronicle.Events.EventType, id: "ess-customer-registered"

    schema do
      field :name, :string
      field :email, :string
    end
  end

  defmodule CustomerRenamed do
    use Cratis.Chronicle.Events.EventType, id: "ess-customer-renamed"

    schema do
      field :name, :string
    end
  end

  defmodule CustomerRemoved do
    use Cratis.Chronicle.Events.EventType, id: "ess-customer-removed"

    schema do
    end
  end

  defmodule OrderPlaced do
    use Cratis.Chronicle.Events.EventType, id: "ess-order-placed"

    schema do
      field :item, :string
    end
  end

  defmodule NoteWritten do
    use Cratis.Chronicle.Events.EventType, id: "ess-note-written"

    schema do
      field :text, :string
    end
  end

  # Stored by a projection.
  defmodule Customer do
    use Cratis.Chronicle.ReadModels.ReadModel,
      id: "essCustomer",
      external_service_sink: [
        service: "ess-customers",
        upsert: "PutCustomer",
        remove: "DeleteCustomer",
        read: "GetCustomer"
      ]

    schema do
      field :id, :string, default: nil
      field :name, :string, default: nil
      field :email, :string, default: nil
    end

    @impl true
    def define(projection) do
      projection
      |> from(CustomerRegistered, set: [id: :event_source_id, name: :name, email: :email])
      |> from(CustomerRenamed, set: [name: :name])
      |> removed_with(CustomerRemoved, [])
    end
  end

  # Stored by a reducer.
  defmodule Note do
    use Cratis.Chronicle.ReadModels.ReadModel,
      id: "essNote",
      external_service_sink: [
        service: "ess-customers",
        upsert: "PutNote",
        read: "GetNote"
      ]

    schema do
      field :id, :string, default: nil
      field :text, :string, default: nil
    end
  end

  defmodule NoteReducer do
    use Cratis.Chronicle.Reducers.Reducer, model: Note, id: "essNoteReducer"

    @impl true
    def reduce(%NoteWritten{text: text}, _model, context),
      do: %Note{id: context.event_source_id, text: text}
  end

  # Stored by a projection, with replay disallowed.
  defmodule Ledger do
    use Cratis.Chronicle.ReadModels.ReadModel,
      id: "essLedger",
      external_service_sink: [
        service: "ess-customers",
        upsert: "PutLedger",
        read: "GetLedger",
        replay: :none
      ]

    schema do
      field :id, :string, default: nil
      field :text, :string, default: nil
    end

    @impl true
    def define(projection) do
      projection |> from(NoteWritten, set: [id: :event_source_id, text: :text])
    end
  end

  # Stored by a projection through a POST, which is not idempotent by its verb: the replay that is not stated
  # derives to none, so the observer is not replayable.
  defmodule Order do
    use Cratis.Chronicle.ReadModels.ReadModel,
      id: "essOrder",
      external_service_sink: [service: "ess-customers", upsert: "PostOrder", read: "GetOrder"]

    schema do
      field :id, :string, default: nil
      field :item, :string, default: nil
    end

    @impl true
    def define(projection) do
      projection |> from(OrderPlaced, set: [id: :event_source_id, item: :item])
    end
  end

  # The same POST declared idempotent, because the service honors the idempotency key: replay is allowed, and
  # stating it is accepted.
  defmodule KeyedOrder do
    use Cratis.Chronicle.ReadModels.ReadModel,
      id: "essKeyedOrder",
      external_service_sink: [
        service: "ess-customers",
        upsert: "PostKeyedOrder",
        read: "GetKeyedOrder",
        replay: :allowed
      ]

    schema do
      field :id, :string, default: nil
      field :item, :string, default: nil
    end

    @impl true
    def define(projection) do
      projection |> from(OrderPlaced, set: [id: :event_source_id, item: :item])
    end
  end

  # Replay stated allowed over the POST that is not idempotent: the kernel refuses this at registration.
  defmodule RefusedOrder do
    use Cratis.Chronicle.ReadModels.ReadModel,
      id: "essRefusedOrder",
      external_service_sink: [
        service: "ess-customers",
        upsert: "PostOrder",
        read: "GetOrder",
        replay: :allowed
      ]

    schema do
      field :id, :string, default: nil
      field :item, :string, default: nil
    end

    @impl true
    def define(projection) do
      projection |> from(OrderPlaced, set: [id: :event_source_id, item: :item])
    end
  end

  # Operations of the service the specs write to. The verb decides the idempotency of the typed ones unless the
  # operation says it.
  defp customers_service(url) do
    fn builder ->
      builder
      |> DefinitionBuilder.http(url)
      |> DefinitionBuilder.allow_writes()
      |> DefinitionBuilder.http_put_upsert("PutCustomer", "/customers/{key}")
      |> DefinitionBuilder.http_delete_remove("DeleteCustomer", "/customers/{key}", body: :empty)
      |> DefinitionBuilder.http_get_read("GetCustomer", "/customers/{key}", body: :empty)
      |> DefinitionBuilder.http_put_upsert("PutNote", "/notes/{key}")
      |> DefinitionBuilder.http_get_read("GetNote", "/notes/{key}", body: :empty)
      |> DefinitionBuilder.http_put_upsert("PutLedger", "/ledgers/{key}")
      |> DefinitionBuilder.http_get_read("GetLedger", "/ledgers/{key}", body: :empty)
      |> DefinitionBuilder.http_post_upsert("PostOrder", "/orders/{key}")
      |> DefinitionBuilder.http_get_read("GetOrder", "/orders/{key}", body: :empty)
      |> DefinitionBuilder.http_post_upsert("PostKeyedOrder", "/keyed-orders/{key}",
        idempotency: :idempotent
      )
      |> DefinitionBuilder.http_get_read("GetKeyedOrder", "/keyed-orders/{key}", body: :empty)
    end
  end

  setup_all do
    prefix = System.get_env("CHRONICLE_INTEGRATION_EVENT_STORE_PREFIX", "ess-elixir")
    {:ok, service} = HttpExternalService.start()
    url = HttpExternalService.kernel_url(service)

    {:ok, _} =
      Cratis.Chronicle.Client.start_link(
        name: :ess_it_client,
        connection_string: System.fetch_env!("CHRONICLE_INTEGRATION_CONNECTION_STRING"),
        event_store:
          "#{prefix}-#{System.system_time(:millisecond)}-#{System.unique_integer([:positive])}",
        discover: false,
        event_types: [
          CustomerRegistered,
          CustomerRenamed,
          CustomerRemoved,
          NoteWritten,
          OrderPlaced
        ],
        # The service has to exist before the read models stored in it are registered.
        external_services: [{"ess-customers", customers_service(url)}],
        read_models: [Customer, Note, Ledger, Order, KeyedOrder],
        reducers: [NoteReducer]
      )

    :ok = Cratis.Chronicle.Client.await_registration(:ess_it_client, 60_000)
    on_exit(fn -> HttpExternalService.stop(service) end)
    {:ok, service: service, url: url, prefix: prefix}
  end

  @opts [client: :ess_it_client]

  defp unique_id(prefix), do: "#{prefix}-#{System.unique_integer([:positive])}"

  defp append(id, event) do
    EventLog.append(id, event, @opts)
  end

  # The kernel delivers to the observers asynchronously; wait for the service to see what is expected.
  defp eventually(service, fun, attempts \\ 80) do
    case fun.(HttpExternalService.requests(service)) do
      result when result in [nil, false, []] and attempts > 0 ->
        Process.sleep(250)
        eventually(service, fun, attempts - 1)

      result ->
        result
    end
  end

  defp requests_for(requests, method, path),
    do: Enum.filter(requests, &(&1.method == method and &1.path == path))

  defp json(body), do: Jason.decode!(body)

  test "a projection upserts the read model with an idempotency key and the correlation id", %{
    service: service
  } do
    id = unique_id("customer")
    path = "/customers/#{id}"
    :ok = append(id, %CustomerRegistered{name: "Ada", email: "ada@example.com"})

    [put | _] = eventually(service, &requests_for(&1, "PUT", path))

    assert %{"name" => "Ada", "email" => "ada@example.com"} = json(put.body)
    # The state is read back before it is written, to write only on a difference.
    assert [_ | _] = requests_for(HttpExternalService.requests(service), "GET", path)
    assert String.trim(put.headers["idempotency-key"] || "") != ""
    assert String.trim(put.headers["x-correlation-id"] || "") != ""
    assert json(HttpExternalService.documents(service)[path])["name"] == "Ada"
  end

  test "a removal event sends the remove operation", %{service: service} do
    id = unique_id("customer")
    path = "/customers/#{id}"
    :ok = append(id, %CustomerRegistered{name: "Grace", email: "grace@example.com"})
    eventually(service, &requests_for(&1, "PUT", path))

    :ok = append(id, %CustomerRemoved{})

    assert [_ | _] = eventually(service, &requests_for(&1, "DELETE", path))
    refute Map.has_key?(HttpExternalService.documents(service), path)
  end

  test "state that is unchanged is read back and not written again", %{service: service} do
    id = unique_id("customer")
    path = "/customers/#{id}"
    :ok = append(id, %CustomerRegistered{name: "Linus", email: "linus@example.com"})
    eventually(service, &requests_for(&1, "PUT", path))
    puts = length(requests_for(HttpExternalService.requests(service), "PUT", path))
    gets = length(requests_for(HttpExternalService.requests(service), "GET", path))

    :ok = append(id, %CustomerRenamed{name: "Linus"})

    # The read back is what proves the observer handled the event; only then is "no write" meaningful.
    eventually(service, &(length(requests_for(&1, "GET", path)) > gets))
    requests = HttpExternalService.requests(service)
    assert length(requests_for(requests, "PUT", path)) == puts

    :ok = append(id, %CustomerRenamed{name: "Linus T"})

    eventually(service, &(length(requests_for(&1, "PUT", path)) > puts))
    assert json(HttpExternalService.documents(service)[path])["name"] == "Linus T"
  end

  test "a reducer upserts the read model with an idempotency key and the correlation id", %{
    service: service
  } do
    id = unique_id("note")
    path = "/notes/#{id}"
    :ok = append(id, %NoteWritten{text: "hello"})

    [put | _] = eventually(service, &requests_for(&1, "PUT", path))

    assert %{"text" => "hello"} = json(put.body)
    assert String.trim(put.headers["idempotency-key"] || "") != ""
    assert String.trim(put.headers["x-correlation-id"] || "") != ""
  end

  test "replay that is not stated is derived from the operations", %{service: service} do
    # Observers only count as replayable once they have handled something; give the ones under test an event.
    :ok = append(unique_id("customer"), %CustomerRegistered{name: "R", email: "r@example.com"})
    note = unique_id("note")
    :ok = append(note, %NoteWritten{text: "replay"})
    order = unique_id("order")
    :ok = append(order, %OrderPlaced{item: "book"})
    eventually(service, &requests_for(&1, "PUT", "/ledgers/#{note}"))
    eventually(service, &requests_for(&1, "PUT", "/notes/#{note}"))
    eventually(service, &requests_for(&1, "POST", "/orders/#{order}"))
    eventually(service, &requests_for(&1, "POST", "/keyed-orders/#{order}"))

    ids = replayable_observer_ids()

    # Idempotent by the PUT verb, replay not stated: derived allowed.
    assert "essCustomer" in ids, "a PUT projection is replayable: #{inspect(ids)}"
    assert "essNoteReducer" in ids, "a PUT reducer is replayable: #{inspect(ids)}"
    # Idempotent by the statement over a POST, replay stated allowed: accepted and replayable.
    assert "essKeyedOrder" in ids, "a POST stated idempotent is replayable: #{inspect(ids)}"
    # A POST that says nothing is not idempotent: derived none.
    refute "essOrder" in ids,
           "a POST that is not stated idempotent is not replayable: #{inspect(ids)}"

    # Replay stated none narrows whatever the operations allow.
    refute "essLedger" in ids, "replay none is not replayable: #{inspect(ids)}"
  end

  test "the kernel refuses replay allowed over a write that is not idempotent, naming it", %{
    url: url,
    prefix: prefix
  } do
    # A client of its own, so the refusal does not affect the registration of the others. It gives up on the first
    # refusal: the default is to retry, as a service that is registered later makes the same registration succeed.
    {:ok, _} =
      Cratis.Chronicle.Client.start_link(
        name: :ess_it_refused_client,
        connection_string: System.fetch_env!("CHRONICLE_INTEGRATION_CONNECTION_STRING"),
        event_store: "#{prefix}-refused-#{System.unique_integer([:positive])}",
        discover: false,
        registration: [max_attempts: 1],
        event_types: [OrderPlaced],
        external_services: [{"ess-customers", customers_service(url)}],
        read_models: [RefusedOrder]
      )

    assert {:error, {:failed, %{error: {:register_read_models, %GRPC.RPCError{} = error}}}} =
             Cratis.Chronicle.Client.await_registration(:ess_it_refused_client, 60_000)

    assert error.status == GRPC.Status.failed_precondition()
    assert error.message =~ "PostOrder"
    assert error.message =~ ~r/idempotent/i
  end

  defp replayable_observer_ids(attempts \\ 40) do
    config = Cratis.Chronicle.Client.config(:ess_it_client)
    {:ok, channel} = Cratis.Chronicle.Connections.Connection.channel(config.connection)

    event_types =
      for id <- ["ess-customer-registered", "ess-note-written", "ess-order-placed"] do
        struct(Cratis.Chronicle.Contracts.Observation.EventType,
          Id: id,
          Generation: 1,
          Tombstone: false
        )
      end

    {:ok, response} =
      Observers.Stub.get_replayable_observers_for_event_types(
        channel,
        struct(GetReplayableObserversForEventTypesRequest,
          EventStore: config.event_store,
          Namespace: config.namespace,
          EventTypes: event_types
        )
      )

    ids = response |> unwrap_items() |> Enum.map(& &1."Id")

    if Enum.all?(["essCustomer", "essNoteReducer", "essKeyedOrder"], &(&1 in ids)) or
         attempts == 0 do
      ids
    else
      Process.sleep(250)
      replayable_observer_ids(attempts - 1)
    end
  end

  defp unwrap_items(%{items: items}), do: items
  defp unwrap_items(items) when is_list(items), do: items
end
