# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Sinks.ExternalServiceSink do
  @moduledoc """
  Stores a read model in an external HTTP or gRPC service instead of materializing it in Chronicle.

  The external service is the storage: nothing is kept in Chronicle and the read model is in the
  shape the service expects. A sink names the service and which of its operations to use. The
  operations themselves are declared on the service (see
  `Cratis.Chronicle.ExternalServices.DefinitionBuilder.http_upsert/5` and `grpc_upsert/5`), so the
  same sink configuration serves an HTTP and a gRPC service.

  Declare it on a read model; its projection or reducer then writes there:

      defmodule MyApp.ReadModels.Customer do
        use Cratis.Chronicle.ReadModels.ReadModel,
          external_service_sink: [
            service: "CustomersApi",
            upsert: "PutCustomer",
            remove: "DeleteCustomer",
            read: "GetCustomer",
            replay: :allowed
          ]

        # ...
      end

  ## Options

    * `:service` — **(required)** the name of the registered external service.
    * `:upsert` — **(required)** the name of the operation that stores an instance.
    * `:read` — **(required)** the name of the operation that reads an instance back. Chronicle
      compares the computed state with the state read back and writes only on a difference.
    * `:remove` — the name of the operation that removes an instance. Without it, removals are refused.
    * `:replay` — `:allowed` (default) re-sends state with the same idempotency keys when the
      observer is replayed; `:disallowed` makes the observer non-replayable.

  The service must allow writes (`DefinitionBuilder.allow_writes/1`) and be registered before the
  read model is. A read model carrying compliance markers (`pii`, `encrypted`) is refused by the
  kernel, and the external-services destination policy applies to the writes.
  """

  alias Bcl.Guid, as: BclGuid
  alias Cratis.Chronicle.Contracts.ReadModels.{ExternalServiceSinkConfiguration, SinkDefinition}
  alias Cratis.Chronicle.Sinks.WellKnownSinkTypes

  @enforce_keys [:service, :upsert, :read]
  defstruct [:service, :upsert, :remove, :read, replay: :allowed]

  @type replay :: :allowed | :disallowed

  @type t :: %__MODULE__{
          service: String.t(),
          upsert: String.t(),
          remove: String.t() | nil,
          read: String.t(),
          replay: replay()
        }

  @doc """
  Builds the sink configuration from its options, raising `ArgumentError` when it is unusable.
  """
  @spec new(keyword() | t()) :: t()
  def new(%__MODULE__{} = sink), do: sink

  def new(opts) when is_list(opts) do
    unknown = Keyword.keys(opts) -- [:service, :upsert, :remove, :read, :replay]

    if unknown != [] do
      raise ArgumentError,
            "unknown external service sink option(s) #{inspect(unknown)}; " <>
              "use :service, :upsert, :remove, :read and :replay"
    end

    replay = Keyword.get(opts, :replay, :allowed)

    unless replay in [:allowed, :disallowed] do
      raise ArgumentError,
            "the replay of an external service sink is :allowed or :disallowed, got #{inspect(replay)}"
    end

    %__MODULE__{
      service: required!(opts, :service),
      upsert: required!(opts, :upsert),
      read: required!(opts, :read),
      remove: optional!(opts, :remove),
      replay: replay
    }
  end

  def new(other) do
    raise ArgumentError,
          "an external service sink is configured with a keyword list, got #{inspect(other)}"
  end

  @doc false
  @spec to_proto(t()) :: SinkDefinition.t()
  def to_proto(%__MODULE__{} = sink) do
    struct(SinkDefinition,
      ConfigurationId: struct(BclGuid),
      TypeId: WellKnownSinkTypes.external_service(),
      ExternalService:
        struct(ExternalServiceSinkConfiguration,
          Service: sink.service,
          Upsert: sink.upsert,
          Remove: sink.remove || "",
          Read: sink.read,
          Replay: if(sink.replay == :disallowed, do: :Disallowed, else: :Allowed)
        )
    )
  end

  defp required!(opts, key) do
    case Keyword.get(opts, key) do
      value when is_binary(value) ->
        if String.trim(value) == "", do: blank!(key), else: value

      nil ->
        raise ArgumentError, "an external service sink needs :#{key}"

      other ->
        raise ArgumentError,
              "the :#{key} of an external service sink is a name, got #{inspect(other)}"
    end
  end

  defp optional!(opts, key) do
    case Keyword.get(opts, key) do
      nil -> nil
      _ -> required!(opts, key)
    end
  end

  defp blank!(key),
    do: raise(ArgumentError, "the :#{key} of an external service sink cannot be blank")
end
