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
            read: "GetCustomer"
          ]

        # ...
      end

  ## Options

    * `:service` — **(required)** the name of the registered external service.
    * `:upsert` — **(required)** the name of the operation that stores an instance.
    * `:read` — **(required)** the name of the operation that reads an instance back. Chronicle
      compares the computed state with the state read back and writes only on a difference.
    * `:remove` — the name of the operation that removes an instance. Without it, removals are refused.
    * `:replay` — a policy that can only *narrow* what the write operations allow. Not stated
      (`:derived`, the default) it is derived: replay is allowed when every write operation the
      sink uses, in every service of `:then` too, is idempotent, otherwise the observer is not
      replayable. `:allowed` re-sends state with the same idempotency keys when the observer is
      replayed and is **refused by the kernel** when a write operation is not idempotent (the
      refusal names the operation: mark it idempotent if the service honors the key, or use
      `:none`). `:none` (or its older name `:disallowed`) makes the observer non-replayable and is
      always accepted.
    * `:then` — further services the same state is written to, in order after the first, each a
      keyword list of `:service`, `:upsert`, `:read` and optionally `:remove`. A removal goes the
      other way, the last service first, so a resource that depends on another is removed before
      the one it depends on. Every service needs a read operation and a service can be named once.

  The service must allow writes (`DefinitionBuilder.allow_writes/1`) and be registered before the
  read model is. A read model carrying compliance markers (`pii`, `encrypted`) is refused by the
  kernel, and the external-services destination policy applies to the writes.
  """

  alias Bcl.Guid, as: BclGuid

  alias Cratis.Chronicle.Contracts.ReadModels.{
    ExternalServiceSinkConfiguration,
    ExternalServiceSinkTarget,
    SinkDefinition
  }

  alias Cratis.Chronicle.Sinks.WellKnownSinkTypes

  @enforce_keys [:service, :upsert, :read]
  defstruct [:service, :upsert, :remove, :read, replay: :derived, then: []]

  @type replay :: :derived | :allowed | :none

  @type target :: %{
          service: String.t(),
          upsert: String.t(),
          read: String.t(),
          remove: String.t() | nil
        }

  @type t :: %__MODULE__{
          service: String.t(),
          upsert: String.t(),
          remove: String.t() | nil,
          read: String.t(),
          replay: replay(),
          then: [target()]
        }

  @doc """
  Builds the sink configuration from its options, raising `ArgumentError` when it is unusable.
  """
  @spec new(keyword() | t()) :: t()
  def new(%__MODULE__{} = sink), do: sink

  def new(opts) when is_list(opts) do
    unknown = Keyword.keys(opts) -- [:service, :upsert, :remove, :read, :replay, :then]

    if unknown != [] do
      raise ArgumentError,
            "unknown external service sink option(s) #{inspect(unknown)}; " <>
              "use :service, :upsert, :remove, :read, :replay and :then"
    end

    replay = replay!(Keyword.get(opts, :replay, :derived))

    service = required!(opts, :service)

    %__MODULE__{
      service: service,
      upsert: required!(opts, :upsert),
      read: required!(opts, :read),
      remove: optional!(opts, :remove),
      replay: replay,
      then: targets!(Keyword.get(opts, :then, []), service)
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
          Replay: replay_to_proto(sink.replay),
          Then: Enum.map(sink.then, &target_to_proto/1)
        )
    )
  end

  # :disallowed is the name this option had before replay could be derived; the wire value is the same.
  defp replay!(replay) when replay in [:derived, :allowed, :none], do: replay
  defp replay!(:disallowed), do: :none

  defp replay!(other) do
    raise ArgumentError,
          "the replay of an external service sink is :derived (the default), :allowed or :none, got #{inspect(other)}"
  end

  defp replay_to_proto(:derived), do: :Derived
  defp replay_to_proto(:allowed), do: :Allowed
  defp replay_to_proto(:none), do: :Disallowed

  defp target_to_proto(target) do
    struct(ExternalServiceSinkTarget,
      Service: target.service,
      Upsert: target.upsert,
      Remove: target.remove || "",
      Read: target.read
    )
  end

  defp targets!(targets, first) when is_list(targets) do
    {targets, _names} =
      Enum.map_reduce(targets, MapSet.new([String.trim(first)]), fn target, names ->
        unless Keyword.keyword?(target) do
          raise ArgumentError,
                "a further service of an external service sink is a keyword list, got #{inspect(target)}"
        end

        unknown = Keyword.keys(target) -- [:service, :upsert, :remove, :read]

        if unknown != [] do
          raise ArgumentError,
                "unknown option(s) #{inspect(unknown)} on a further service of an external service sink; " <>
                  "use :service, :upsert, :read and :remove"
        end

        service = required!(target, :service)

        if MapSet.member?(names, String.trim(service)) do
          raise ArgumentError,
                "an external service sink names the service #{inspect(service)} more than once"
        end

        built = %{
          service: service,
          upsert: required!(target, :upsert),
          read: required!(target, :read),
          remove: optional!(target, :remove)
        }

        {built, MapSet.put(names, String.trim(service))}
      end)

    targets
  end

  defp targets!(other, _first) do
    raise ArgumentError,
          "the :then of an external service sink is a list of services, got #{inspect(other)}"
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
