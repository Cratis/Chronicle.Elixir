# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Secrets do
  @moduledoc """
  Idiomatic API for the Chronicle Kernel's write-only secret store.

  A secret is a named value the Kernel keeps encrypted and uses when it builds a request for an
  external service: an operation declares the secrets it needs by name (`:secret_headers` and
  `:secret_values` of `Cratis.Chronicle.ExternalServices.DefinitionBuilder`), so a credential is never
  part of a registration, an event or a read model. The store is **write-only**: you can set, replace,
  remove and list secrets, but nothing returns a value, not even to the client that set it.

  Mirrors the C# client's `IEventStore.Secrets`.

  ## Scopes

    * `:event_store` (the default) — the secret is visible to every namespace of the event store.
    * `:namespace` — the secret belongs to the namespace the client works in, and takes precedence over
      an event store secret of the same name.
    * `:global` — visible to every event store, so only an administrator can set or remove it.

  The Kernel resolves a name from the narrowest scope to the widest: namespace, event store, global.

  ## Example

      :ok = Cratis.Chronicle.Secrets.set("orders-api-key", api_key)
      :ok = Cratis.Chronicle.Secrets.set("orders-api-key", tenant_key, scope: :namespace)
      :ok = Cratis.Chronicle.Secrets.set("shared-webhook-token", token, scope: :global)

      {:ok, [%Cratis.Chronicle.Secrets.SecretDescription{name: "orders-api-key"} | _]} =
        Cratis.Chronicle.Secrets.list()

      {:ok, true} = Cratis.Chronicle.Secrets.remove("orders-api-key", scope: :namespace)

  A name is 1 to 200 characters of letters, digits, space and `_ . - @ :`; a value is 1 to 65536
  characters. The Kernel refuses anything else with `{:error, {:validation_results, results}}`, and never
  repeats a value.

  ## Options

    * `:client` — the client name (default: `Cratis.Chronicle.Client`)
    * `:scope` — `:event_store` (default), `:namespace` or `:global`, for `set/3` and `remove/2`
  """

  alias Cratis.Chronicle.Connections.{CallDeadline, Connection}

  alias Cratis.Chronicle.Contracts.Secrets.{
    AllSecretsRequest,
    RemoveGlobalSecretRequest,
    RemoveSecretRequest,
    SetGlobalSecretRequest,
    SetSecretRequest
  }

  alias Cratis.Chronicle.Contracts.Secrets.Secrets, as: Service
  alias Cratis.Chronicle.WireResult

  @scopes [:global, :event_store, :namespace]

  @typedoc "Where a secret lives."
  @type scope :: :global | :event_store | :namespace

  defmodule SecretDescription do
    @moduledoc """
    A secret as listed: its name and where it lives. There is no value; the store is write-only.
    """

    @enforce_keys [:name, :scope]
    defstruct name: nil, scope: :event_store, event_store: "", namespace: "", modified: nil

    @type t :: %__MODULE__{
            name: String.t(),
            scope: Cratis.Chronicle.Secrets.scope(),
            event_store: String.t(),
            namespace: String.t(),
            modified: DateTime.t() | nil
          }
  end

  @doc """
  Sets or replaces the secret `name` in the given `:scope`.
  """
  @spec set(String.t(), String.t(), keyword()) :: :ok | {:error, term()}
  def set(name, value, opts \\ []) when is_binary(name) and is_binary(value) do
    scope = scope!(opts)

    with {:ok, channel, config} <- resolve_channel(opts),
         {:ok, envelope} <-
           call(channel, :set_secret, :set_global_secret, scope, fn
             :global ->
               struct(SetGlobalSecretRequest, Name: name, Value: value)

             scope ->
               struct(SetSecretRequest,
                 EventStore: config.event_store,
                 Namespace: namespace(scope, config),
                 Name: name,
                 Value: value
               )
           end),
         {:ok, _} <- WireResult.unwrap(envelope) do
      :ok
    end
  end

  @doc """
  Removes the secret `name` from the given `:scope`. Returns `{:ok, true}` when it existed.
  """
  @spec remove(String.t(), keyword()) :: {:ok, boolean()} | {:error, term()}
  def remove(name, opts \\ []) when is_binary(name) do
    scope = scope!(opts)

    with {:ok, channel, config} <- resolve_channel(opts),
         {:ok, envelope} <-
           call(channel, :remove_secret, :remove_global_secret, scope, fn
             :global ->
               struct(RemoveGlobalSecretRequest, Name: name)

             scope ->
               struct(RemoveSecretRequest,
                 EventStore: config.event_store,
                 Namespace: namespace(scope, config),
                 Name: name
               )
           end) do
      WireResult.unwrap(envelope)
    end
  end

  @doc """
  Lists the secrets the event store sees, across every scope. Names and scopes only; no value.
  """
  @spec list(keyword()) :: {:ok, [SecretDescription.t()]} | {:error, term()}
  def list(opts \\ []) when is_list(opts) do
    with {:ok, channel, config} <- resolve_channel(opts),
         {:ok, envelope} <-
           Service.Stub.all_secrets(
             channel,
             struct(AllSecretsRequest, EventStore: config.event_store),
             CallDeadline.opts(Service.Stub, :all_secrets)
           ),
         {:ok, secrets} <- WireResult.unwrap(envelope) do
      {:ok, Enum.map(secrets, &describe/1)}
    end
  end

  defp call(channel, event_store_function, global_function, scope, build) do
    {function, request} =
      if scope == :global,
        do: {global_function, build.(:global)},
        else: {event_store_function, build.(scope)}

    apply(Service.Stub, function, [channel, request, CallDeadline.opts(Service.Stub, function)])
  end

  # An empty namespace is the event store scope.
  defp namespace(:namespace, config), do: config.namespace
  defp namespace(:event_store, _config), do: ""

  defp scope!(opts) do
    case Keyword.get(opts, :scope, :event_store) do
      scope when scope in @scopes ->
        scope

      other ->
        raise ArgumentError,
              "the scope of a secret is :event_store, :namespace or :global, got #{inspect(other)}"
    end
  end

  defp describe(secret) do
    %SecretDescription{
      name: secret."Name",
      scope: scope_from_wire(secret."Scope"),
      event_store: secret."EventStore",
      namespace: secret."Namespace",
      modified: modified(secret."Modified")
    }
  end

  defp scope_from_wire(:Global), do: :global
  defp scope_from_wire(:Namespace), do: :namespace
  defp scope_from_wire(_event_store), do: :event_store

  defp modified(%{Value: value}) when is_binary(value) and value != "" do
    case DateTime.from_iso8601(value) do
      {:ok, at, _offset} -> at
      _ -> nil
    end
  end

  defp modified(_none), do: nil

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
