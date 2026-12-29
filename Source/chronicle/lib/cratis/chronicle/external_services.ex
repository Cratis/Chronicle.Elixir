# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.ExternalServices do
  @moduledoc """
  Idiomatic API for registering external service definitions with Chronicle.

  External services let the Chronicle kernel talk to systems outside the
  event store — an HTTP or gRPC API or a MsSql/PostgreSql database — under a name
  other kernel features (such as captures) can reference.

  ## Registration

      :ok =
        Cratis.Chronicle.ExternalServices.register("payments-api", fn builder ->
          builder
          |> Cratis.Chronicle.ExternalServices.DefinitionBuilder.http("https://payments.example.com")
          |> Cratis.Chronicle.ExternalServices.DefinitionBuilder.with_bearer_token(
            System.fetch_env!("PAYMENTS_API_TOKEN")
          )
        end)

  Registered this way, a service exists only once the call returns. A read model stored in an
  external service (see `Cratis.Chronicle.Sinks.ExternalServiceSink`) is refused by the kernel
  unless its service is already registered, so declare such services with the `:external_services`
  start option of `Cratis.Chronicle.Client` instead: the client registers them before the read
  models.

  ## Options

    * `:client` — the client name (default: `Cratis.Chronicle.Client`)
  """

  alias Cratis.Chronicle.Connections.Connection
  alias Cratis.Chronicle.ExternalServices.{Definition, DefinitionBuilder}
  alias Cratis.Chronicle.WireResult
  alias Cratis.Chronicle.Contracts.ExternalServices.AddExternalServicesRequest
  alias Cratis.Chronicle.Contracts.ExternalServices.ExternalServices, as: ExternalServicesService

  @doc """
  Registers an external service.

  `configure` receives a `Cratis.Chronicle.ExternalServices.DefinitionBuilder` and
  must return it (or a continuation of it) after configuring the endpoint.
  """
  @spec register(String.t(), (DefinitionBuilder.t() -> DefinitionBuilder.t()), keyword()) ::
          :ok | {:error, term()}
  def register(name, configure, opts \\ [])
      when is_binary(name) and is_function(configure, 1) and is_list(opts) do
    with {:ok, channel, config} <- resolve_channel(opts) do
      add_definitions(channel, config.event_store, [build_definition(name, configure)])
    end
  end

  @doc """
  Registers several external services in one call, each given as `{name, configure}` with the
  `configure` function of `register/3`.

  This is what the `:external_services` start option of `Cratis.Chronicle.Client` runs, before the
  read models are registered, on the channel and event store the client registers against.
  """
  @spec register_all(GRPC.Channel.t(), String.t(), [
          {String.t(), (DefinitionBuilder.t() -> DefinitionBuilder.t())}
        ]) ::
          :ok | {:error, term()}
  def register_all(_channel, _event_store, []), do: :ok

  def register_all(channel, event_store, services) when is_list(services) do
    definitions =
      Enum.map(services, fn {name, configure}
                            when is_binary(name) and is_function(configure, 1) ->
        build_definition(name, configure)
      end)

    add_definitions(channel, event_store, definitions)
  end

  defp build_definition(name, configure) do
    DefinitionBuilder.new()
    |> configure.()
    |> ensure_builder!(name)
    |> DefinitionBuilder.build(name, name)
  end

  defp add_definitions(channel, event_store, definitions) do
    request =
      struct(AddExternalServicesRequest,
        EventStore: event_store,
        ExternalServices: Enum.map(definitions, &Definition.to_proto/1)
      )

    case ExternalServicesService.Stub.add_external_services(
           channel,
           request,
           Cratis.Chronicle.Connections.CallDeadline.opts(
             ExternalServicesService.Stub,
             :add_external_services
           )
         ) do
      {:ok, envelope} -> with {:ok, _} <- WireResult.unwrap(envelope), do: :ok
      {:error, reason} -> {:error, reason}
    end
  end

  defp ensure_builder!(%DefinitionBuilder{} = builder, _name), do: builder

  defp ensure_builder!(_other, name) do
    raise ArgumentError,
          "external service #{name} must return a Cratis.Chronicle.ExternalServices.DefinitionBuilder"
  end

  defp resolve_channel(opts) do
    client = Keyword.get(opts, :client, Cratis.Chronicle.Client)

    case Cratis.Chronicle.Client.config(client) do
      config when is_map(config) ->
        case Connection.channel(config.connection) do
          {:ok, channel} -> {:ok, channel, config}
          error -> error
        end

      _ ->
        {:error, :no_client}
    end
  end
end
