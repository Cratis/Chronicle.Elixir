# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Seeding do
  @moduledoc """
  Accumulates and registers seed events with Chronicle.

  This module provides a builder API for accumulating events during seeder
  discovery, then organizing and sending them to the Chronicle server.

  ## Usage

  Typically used within a `Cratis.Chronicle.Seeding.Seeder.seed/1` callback:

      def seed(builder) do
        builder
        |> Cratis.Chronicle.Seeding.for(MyEvent, "aggregate-1", [%MyEvent{...}])
        |> Cratis.Chronicle.Seeding.for_event_source("aggregate-2", [%Event1{...}, %Event2{...}])
      end

  ## Lifecycle

  1. **Discovery** — `discover/2` finds all seeder modules
  2. **Accumulation** — Each seeder's `seed/1` is called, populating the builder
  3. **Registration** — `register/1` organizes entries and sends them to Chronicle

  Events are organized by:
    * Global vs. namespaced
    * Event type and event source (dual organization for server efficiency)
  """

  @type event_source_id :: String.t()
  @type namespace :: String.t()

  @type seeding_entry :: %{
          event_source_id: event_source_id(),
          event_type_id: String.t(),
          event: struct(),
          tags: [String.t()],
          is_global: boolean(),
          target_namespace: namespace() | nil
        }

  @type has_events_for_fun ::
          (event_source_id(), keyword() -> {:ok, boolean()} | {:error, term()})
  @type append_many_fun :: (event_source_id(), [struct()], keyword() -> :ok | {:error, term()})

  @type t :: %__MODULE__{
          entries: [seeding_entry()],
          event_types: module(),
          connection: atom(),
          event_store: String.t(),
          namespace: String.t(),
          client: atom() | nil,
          has_events_for: has_events_for_fun() | nil,
          append_many: append_many_fun() | nil,
          seed_events: (map() -> :ok | {:error, term()}) | nil
        }

  defstruct entries: [],
            event_types: nil,
            connection: nil,
            event_store: nil,
            namespace: nil,
            client: nil,
            has_events_for: nil,
            append_many: nil,
            seed_events: nil

  @doc """
  Discovers seeder modules and invokes them to populate the builder.

  Iterates through all provided seeder modules, instantiates each, calls
  `seed/1`, and accumulates their events.

  Returns the populated builder struct.
  """
  @spec discover(t(), [module()]) :: t()
  def discover(%__MODULE__{} = builder, seeder_modules) when is_list(seeder_modules) do
    Enum.reduce(seeder_modules, builder, fn module, acc ->
      try do
        case module.seed(acc) do
          %__MODULE__{} = updated ->
            updated

          :ok ->
            acc

          other ->
            raise "Seeder #{inspect(module)} returned #{inspect(other)}, expected builder or :ok"
        end
      rescue
        e ->
          require Logger

          Logger.error(
            "Failed to execute seeder #{inspect(module)}: #{Exception.message(e)}; " <>
              "none of its entries are seeded"
          )

          acc
      end
    end)
  end

  @doc """
  Seeds events of a specific type for an event source.

  ## Parameters

    * `builder` — the seeding builder
    * `event_type` — the event type module (must `use Cratis.Chronicle.Events.EventType`)
    * `event_source_id` — the event source (aggregate) ID
    * `events` — list of event structs

  ## Example

      builder
      |> Cratis.Chronicle.Seeding.for(MyApp.Events.AccountOpened, "account-1", [
        %MyApp.Events.AccountOpened{account_id: "account-1", owner_name: "Alice"}
      ])
  """
  @spec for(t(), module(), event_source_id(), [struct()]) :: t()
  def for(%__MODULE__{} = builder, event_type, event_source_id, events)
      when is_atom(event_type) and is_binary(event_source_id) and is_list(events) do
    event_type_id = event_type.__chronicle_event_type__(:id)

    entries =
      Enum.map(events, fn event ->
        tags = extract_tags(event)

        %{
          event_source_id: event_source_id,
          event_type_id: event_type_id,
          event: event,
          tags: tags,
          is_global: true,
          target_namespace: nil
        }
      end)

    %{builder | entries: builder.entries ++ entries}
  end

  @doc """
  Seeds multiple event types for a single event source.

  ## Parameters

    * `builder` — the seeding builder
    * `event_source_id` — the event source (aggregate) ID
    * `events` — list of event structs (can be different types)

  ## Example

      builder
      |> Cratis.Chronicle.Seeding.for_event_source("account-1", [
        %MyApp.Events.AccountOpened{account_id: "account-1", owner_name: "Alice"},
        %MyApp.Events.FundsDeposited{account_id: "account-1", amount: 500}
      ])
  """
  @spec for_event_source(t(), event_source_id(), [struct()]) :: t()
  def for_event_source(%__MODULE__{} = builder, event_source_id, events)
      when is_binary(event_source_id) and is_list(events) do
    entries =
      Enum.map(events, fn event ->
        event_type = event.__struct__
        event_type_id = event_type.__chronicle_event_type__(:id)
        tags = extract_tags(event)

        %{
          event_source_id: event_source_id,
          event_type_id: event_type_id,
          event: event,
          tags: tags,
          is_global: true,
          target_namespace: nil
        }
      end)

    %{builder | entries: builder.entries ++ entries}
  end

  @doc """
  Scopes subsequent events to a specific namespace.

  Returns a scoped builder that targets the given namespace.

  ## Parameters

    * `builder` — the seeding builder
    * `namespace` — the target namespace
    * `fun` — a function receiving a scoped builder

  ## Example

      builder
      |> Cratis.Chronicle.Seeding.for_namespace("production", fn scoped ->
        scoped
        |> Cratis.Chronicle.Seeding.for(MyEvent, "aggregate-1", [%MyEvent{...}])
      end)
  """
  @spec for_namespace(t(), namespace(), (t() -> t())) :: t()
  def for_namespace(%__MODULE__{} = builder, namespace, fun)
      when is_binary(namespace) and is_function(fun, 1) do
    scoped = %{builder | namespace: namespace}
    result = fun.(scoped)

    # Update entries to mark them as namespaced
    updated_entries =
      Enum.map(result.entries -- builder.entries, fn entry ->
        %{entry | is_global: false, target_namespace: namespace}
      end)

    %{builder | entries: builder.entries ++ updated_entries}
  end

  @doc """
  Registers all accumulated seed events with Chronicle.

  Organizes entries by global/namespaced, then by event type and event source,
  and hands them to the kernel's seeding service, which owns the rest: it tracks what it has
  already applied (by event source, event type, content and tags), so a **new entry added to an
  event source that was seeded before is applied**, an entry that was applied is not applied
  again, and global entries reach every namespace the kernel knows - exactly as with the .NET
  client. Re-running on every start is therefore safe.

  A seeder whose `seed/1` raises is logged as an error and contributes **none** of its entries
  (a seeder is applied whole or not at all); the other seeders still run. Tags declared on the
  event type (`tags:`) are sent with each entry.

  This is typically called automatically by `Cratis.Chronicle.Client` during startup.
  """
  @spec register(t()) :: :ok | {:error, term()}
  def register(%__MODULE__{entries: entries} = _builder) when length(entries) == 0 do
    require Logger
    Logger.debug("No seed events to register")
    :ok
  end

  def register(%__MODULE__{has_events_for: nil, append_many: nil} = builder) do
    require Logger

    Logger.info(
      "Registering #{length(builder.entries)} seed event(s) with the kernel's seeding service"
    )

    seed_events(builder).(build_seed_request(builder))
  end

  # Client-side seeding (append when the event source is empty). Kept for callers that inject
  # their own `:has_events_for` / `:append_many`; the default path above uses the kernel.
  def register(%__MODULE__{} = builder) do
    require Logger

    global_entries = Enum.filter(builder.entries, & &1.is_global)
    namespaced_entries = Enum.reject(builder.entries, & &1.is_global)

    Logger.info(
      "Registering #{length(global_entries)} global seed events and #{length(namespaced_entries)} namespaced seed events"
    )

    builder
    |> group_entries_by_target()
    |> Enum.reduce_while(:ok, fn {{namespace, event_source_id}, entries}, :ok ->
      opts = [client: builder.client, namespace: namespace]

      case has_events_for(builder).(event_source_id, opts) do
        {:ok, true} ->
          Logger.debug(
            "Skipping seed data for #{event_source_id} in #{namespace}; events already exist"
          )

          {:cont, :ok}

        {:ok, false} ->
          case append_many(builder).(event_source_id, Enum.map(entries, & &1.event), opts) do
            :ok -> {:cont, :ok}
            {:error, reason} -> {:halt, {:error, reason}}
          end

        {:error, reason} ->
          {:halt, {:error, reason}}
      end
    end)
  end

  @doc """
  Builds the kernel's `SeedEventsRequest` from the accumulated entries: global entries grouped by
  event type and by event source, namespaced entries grouped per namespace.
  """
  @spec build_seed_request(t()) :: map()
  def build_seed_request(%__MODULE__{} = builder) do
    {global, namespaced} = Enum.split_with(builder.entries, & &1.is_global)

    {global_by_type, global_by_source} = group_for_wire(global)

    namespaced_entries =
      namespaced
      |> Enum.group_by(&(&1.target_namespace || builder.namespace))
      |> Enum.sort_by(&elem(&1, 0))
      |> Enum.map(fn {namespace, entries} ->
        {by_type, by_source} = group_for_wire(entries)

        struct(Cratis.Chronicle.Contracts.Seeding.NamespacedSeedEntries,
          Namespace: namespace,
          ByEventType: by_type,
          ByEventSource: by_source
        )
      end)

    struct(Cratis.Chronicle.Contracts.Seeding.SeedEventsRequest,
      EventStore: builder.event_store,
      GlobalByEventType: global_by_type,
      GlobalByEventSource: global_by_source,
      NamespacedEntries: namespaced_entries
    )
  end

  defp group_for_wire(entries) do
    wire_entries = Enum.map(entries, &{&1, to_wire_entry(&1)})

    by_type =
      wire_entries
      |> Enum.group_by(fn {entry, _} -> entry.event_type_id end, &elem(&1, 1))
      |> Enum.sort_by(&elem(&1, 0))
      |> Enum.map(fn {id, wire} ->
        struct(Cratis.Chronicle.Contracts.Seeding.EventTypeSeedEntries,
          EventTypeId: id,
          Entries: wire
        )
      end)

    by_source =
      wire_entries
      |> Enum.group_by(fn {entry, _} -> entry.event_source_id end, &elem(&1, 1))
      |> Enum.sort_by(&elem(&1, 0))
      |> Enum.map(fn {id, wire} ->
        struct(Cratis.Chronicle.Contracts.Seeding.EventSourceSeedEntries,
          EventSourceId: id,
          Entries: wire
        )
      end)

    {by_type, by_source}
  end

  defp to_wire_entry(entry) do
    struct(Cratis.Chronicle.Contracts.Seeding.SeedingEntry,
      EventSourceId: entry.event_source_id,
      EventTypeId: entry.event_type_id,
      Content: Cratis.Chronicle.Serialization.to_json(entry.event, :camel),
      Tags: entry.tags,
      EventSourceType: "",
      EventStreamType: "",
      EventStreamId: ""
    )
  end

  defp seed_events(%__MODULE__{seed_events: fun}) when is_function(fun, 1), do: fun

  defp seed_events(%__MODULE__{client: client}) do
    fn request -> send_seed_request(client || Cratis.Chronicle.Client, request) end
  end

  defp send_seed_request(client, request) do
    with config when is_map(config) <- Cratis.Chronicle.Client.config(client),
         {:ok, channel} <- Cratis.Chronicle.Connections.Connection.channel(config.connection),
         {:ok, envelope} <-
           Cratis.Chronicle.Contracts.Seeding.EventSeeding.Stub.seed_events(
             channel,
             request,
             Cratis.Chronicle.Connections.CallDeadline.opts(
               Cratis.Chronicle.Contracts.Seeding.EventSeeding.Stub,
               :seed_events
             )
           ),
         {:ok, _} <- Cratis.Chronicle.WireResult.unwrap(envelope) do
      :ok
    else
      {:error, reason} -> {:error, reason}
      _ -> {:error, :no_client}
    end
  end

  # Private helpers

  defp group_entries_by_target(%__MODULE__{} = builder) do
    builder.entries
    |> Enum.group_by(fn entry -> {target_namespace(entry, builder), entry.event_source_id} end)
    |> Enum.sort_by(fn {{namespace, event_source_id}, _entries} ->
      {namespace, event_source_id}
    end)
  end

  defp target_namespace(%{is_global: true}, %__MODULE__{namespace: namespace}), do: namespace

  defp target_namespace(%{target_namespace: namespace}, %__MODULE__{namespace: default_namespace}) do
    namespace || default_namespace
  end

  defp has_events_for(%__MODULE__{has_events_for: fun}) when is_function(fun, 2), do: fun
  defp has_events_for(_builder), do: &Cratis.Chronicle.has_events_for?/2

  defp append_many(%__MODULE__{append_many: fun}) when is_function(fun, 3), do: fun
  defp append_many(_builder), do: &Cratis.Chronicle.append_many/3

  defp extract_tags(event), do: Cratis.Chronicle.Events.EventType.declared_tags(event)
end
