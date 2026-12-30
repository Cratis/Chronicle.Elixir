# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

# Round trip against a real kernel of the release that brought the write-only secret store, secrets declared by
# operations, and the response path and paging of API captures. The service is the local test server
# (test/support/http_external_service.exs); see external_service_sink_test.exs for how the kernel reaches it and how to
# run these before that release is pinned.
defmodule Cratis.Chronicle.Integration.SecretsAndPagingTest do
  use ExUnit.Case, async: false

  @moduletag :integration

  alias Cratis.Chronicle.Captures
  alias Cratis.Chronicle.EventSequences.EventLog
  alias Cratis.Chronicle.ExternalServices.DefinitionBuilder
  alias Cratis.Chronicle.Secrets
  alias Cratis.Chronicle.Secrets.SecretDescription
  alias Cratis.Chronicle.Testing.HttpExternalService

  @secret_value "integration-secret-value-1"

  defmodule SecretOrderPlaced do
    use Cratis.Chronicle.Events.EventType, id: "sp-secret-order-placed"

    schema do
      field :item, :string
    end
  end

  defmodule ItemListed do
    use Cratis.Chronicle.Events.EventType, id: "sp-item-listed"

    schema do
      field :name, :string
    end
  end

  # Stored in a service whose write operation takes its API key header from a stored secret.
  defmodule SecretOrder do
    use Cratis.Chronicle.ReadModels.ReadModel,
      id: "spSecretOrder",
      external_service_sink: [
        service: "sp-orders",
        upsert: "PutSecretOrder",
        read: "GetSecretOrder"
      ]

    schema do
      field :id, :string, default: nil
      field :item, :string, default: nil
    end

    @impl true
    def define(projection) do
      projection |> from(SecretOrderPlaced, set: [id: :event_source_id, item: :item])
    end
  end

  # Polls the feed of the service a page at a time, the list wrapped in an envelope.
  defmodule FeedCapture do
    use Cratis.Chronicle.Captures.Capture, name: "SpFeedCapture"

    api_source("sp-feed",
      route: "/feed/1",
      poll: "1m",
      response: "data.items",
      paging: {:url, "paging.next"},
      pages: 5
    )

    key("id")

    append ItemListed, when: :added do
      set(:name, "$.name")
    end
  end

  setup_all do
    prefix = System.get_env("CHRONICLE_INTEGRATION_EVENT_STORE_PREFIX", "sp-elixir")

    event_store =
      "#{prefix}-#{System.system_time(:millisecond)}-#{System.unique_integer([:positive])}"

    connection_string = System.fetch_env!("CHRONICLE_INTEGRATION_CONNECTION_STRING")
    {:ok, service} = HttpExternalService.start()
    url = HttpExternalService.kernel_url(service)

    # The first client only creates the event store and stores the secret: a service that names a secret is
    # refused until the secret exists.
    {:ok, _} =
      Cratis.Chronicle.Client.start_link(
        name: :sp_secrets_client,
        connection_string: connection_string,
        event_store: event_store,
        discover: false,
        event_types: [SecretOrderPlaced, ItemListed]
      )

    :ok = Cratis.Chronicle.Client.await_registration(:sp_secrets_client, 60_000)
    :ok = Secrets.set("sp-api-key", @secret_value, client: :sp_secrets_client)

    {:ok, _} =
      Cratis.Chronicle.Client.start_link(
        name: :sp_it_client,
        connection_string: connection_string,
        event_store: event_store,
        discover: false,
        event_types: [SecretOrderPlaced, ItemListed],
        external_services: [
          {"sp-orders",
           fn builder ->
             builder
             |> DefinitionBuilder.http(url)
             |> DefinitionBuilder.allow_writes()
             |> DefinitionBuilder.http_put_upsert("PutSecretOrder", "/secret-orders/{key}",
               secret_headers: %{"X-Api-Key" => "sp-api-key"}
             )
             |> DefinitionBuilder.http_get_read("GetSecretOrder", "/secret-orders/{key}",
               body: :empty,
               secret_headers: %{"X-Api-Key" => "sp-api-key"}
             )
           end},
          {"sp-feed", &DefinitionBuilder.http(&1, url)}
        ],
        read_models: [SecretOrder]
      )

    :ok = Cratis.Chronicle.Client.await_registration(:sp_it_client, 60_000)
    on_exit(fn -> HttpExternalService.stop(service) end)
    {:ok, service: service, url: url}
  end

  @opts [client: :sp_it_client]

  defp eventually(fun, attempts \\ 120) do
    case fun.() do
      result when result in [nil, false, []] and attempts > 0 ->
        Process.sleep(250)
        eventually(fun, attempts - 1)

      result ->
        result
    end
  end

  # The spec talks to its own server through localhost; the kernel reaches it through the kernel host.
  defp put_document(service, path, document) do
    url = "http://localhost:#{HttpExternalService.port(service)}"

    {:ok, {{_, 200, _}, _, _}} =
      :httpc.request(
        :put,
        {String.to_charlist(url <> path), [], ~c"application/json", Jason.encode!(document)},
        [],
        []
      )
  end

  test "a header of an operation carries the stored secret, which no client can read back", %{
    service: service
  } do
    id = "order-#{System.unique_integer([:positive])}"
    path = "/secret-orders/#{id}"
    :ok = EventLog.append(id, %SecretOrderPlaced{item: "book"}, @opts)

    [put | _] =
      eventually(fn ->
        service
        |> HttpExternalService.requests()
        |> Enum.filter(&(&1.method == "PUT" and &1.path == path))
      end)

    assert put.headers["x-api-key"] == @secret_value
    # The value is in no response of the store: listing returns names and scopes only.
    assert {:ok, secrets} = Secrets.list(@opts)

    assert %SecretDescription{scope: :event_store} =
             Enum.find(secrets, &(&1.name == "sp-api-key"))

    refute inspect(secrets) =~ @secret_value
  end

  test "a secret of the namespace takes precedence, and is removed on its own", %{
    service: service
  } do
    :ok = Secrets.set("sp-api-key", "namespace-secret-value", [{:scope, :namespace} | @opts])

    assert {:ok, secrets} = Secrets.list(@opts)

    assert [:event_store, :namespace] ==
             secrets
             |> Enum.filter(&(&1.name == "sp-api-key"))
             |> Enum.map(& &1.scope)
             |> Enum.sort()

    id = "order-#{System.unique_integer([:positive])}"
    path = "/secret-orders/#{id}"
    :ok = EventLog.append(id, %SecretOrderPlaced{item: "pen"}, @opts)

    [put | _] =
      eventually(fn ->
        service
        |> HttpExternalService.requests()
        |> Enum.filter(&(&1.method == "PUT" and &1.path == path))
      end)

    assert put.headers["x-api-key"] == "namespace-secret-value"

    assert {:ok, true} = Secrets.remove("sp-api-key", [{:scope, :namespace} | @opts])
    assert {:ok, false} = Secrets.remove("sp-api-key", [{:scope, :namespace} | @opts])
    assert {:ok, secrets} = Secrets.list(@opts)

    assert [:event_store] ==
             secrets |> Enum.filter(&(&1.name == "sp-api-key")) |> Enum.map(& &1.scope)
  end

  test "registering a service that names a secret that is not stored is refused" do
    result =
      Cratis.Chronicle.ExternalServices.register(
        "sp-missing",
        fn builder ->
          builder
          |> DefinitionBuilder.http("http://localhost:1")
          |> DefinitionBuilder.allow_writes()
          |> DefinitionBuilder.http_put_upsert("Put", "/x/{key}",
            secret_headers: %{"X-Api-Key" => "sp-never-stored"}
          )
        end,
        @opts
      )

    assert {:error, error} = result
    assert inspect(error) =~ "sp-never-stored"
  end

  test "a paged capture follows the next page and reads the list of the envelope", %{
    service: service
  } do
    for {page, names, next} <- [
          {1, ["a-1", "a-2"], "/feed/2"},
          {2, ["b-1", "b-2"], "/feed/3"},
          {3, ["c-1"], nil}
        ] do
      items = Enum.map(names, &%{"id" => &1, "name" => &1})

      put_document(service, "/feed/#{page}", %{
        "data" => %{"items" => items},
        "paging" => %{"next" => next}
      })
    end

    assert {:ok, _saved} = Captures.register(FeedCapture, @opts)
    assert :ok = Captures.start(FeedCapture, @opts)

    sources =
      eventually(fn ->
        {:ok, events} = EventLog.get_from_sequence_number(0, @opts)

        keys =
          events
          |> Enum.map(& &1."Context"."EventSourceId")
          |> Enum.filter(&(&1 in ["a-1", "a-2", "b-1", "b-2", "c-1"]))
          |> Enum.uniq()
          |> Enum.sort()

        if length(keys) >= 5, do: keys
      end)

    assert sources == ["a-1", "a-2", "b-1", "b-2", "c-1"]

    pages =
      service
      |> HttpExternalService.requests()
      |> Enum.filter(&(&1.method == "GET" and String.starts_with?(&1.path, "/feed/")))
      |> Enum.map(& &1.path)
      |> Enum.uniq()
      |> Enum.sort()

    assert pages == ["/feed/1", "/feed/2", "/feed/3"]

    assert :ok = Captures.stop(FeedCapture, @opts)
    assert :ok = Captures.delete(FeedCapture, @opts)
  end
end
