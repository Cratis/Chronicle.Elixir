# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Events.EventTypes do
  @moduledoc """
  Registers event types with a Chronicle event store.

  Called automatically by `Cratis.Chronicle.Registration.Coordinator` during startup.
  You can also call it directly to register event types at runtime.

  ## Example

      {:ok, channel} = Cratis.Chronicle.Connections.Connection.channel(:my_conn)

      :ok =
        Cratis.Chronicle.Events.EventTypes.register(
          channel,
          "my-store",
          [MyApp.Events.AccountOpened],
          [MyApp.Migrations.AccountOpenedV2Migration]
        )
  """

  alias Cratis.Chronicle.Contracts.Host.Server.Stub, as: Server
  alias Cratis.Chronicle.Events.Migrators
  alias Cratis.Chronicle.Schemas.{EventPropertyDefaults, JsonSchemaGenerator}

  alias Cratis.Chronicle.WireResult

  alias Cratis.Chronicle.Contracts.EventTypes.{
    EventTypes,
    RegisterEventTypesRequest,
    EventTypeRegistration,
    EventType,
    EventTypeGenerationDefinition,
    EventTypeMigrationDefinition
  }

  @unknown_generation_schema "{}"
  @nullable_marker_since Version.parse!("19.226.1")

  @doc """
  Registers event type modules and their migrations with Chronicle.

  Each event type module must `use Cratis.Chronicle.Events.EventType`. Chronicle groups all
  known generations of the same event type into a single registration, includes
  schemas for each known generation, and attaches any registered migrations.

  Returns `:ok` on success or `{:error, reason}` on failure.
  """
  @spec register(term(), String.t(), [module()], [module()]) :: :ok | {:error, term()}
  def register(channel, event_store, event_type_modules, migration_modules \\ [])

  def register(_channel, _event_store, [], _migration_modules), do: :ok

  def register(channel, event_store, event_type_modules, migration_modules)
      when is_list(event_type_modules) and is_list(migration_modules) do
    migrators = Migrators.new(migration_modules)

    groups =
      event_type_modules |> Enum.uniq() |> Enum.group_by(& &1.__chronicle_event_type__(:id))

    registrations = build_registrations(groups, event_store, migrators, true)

    registrations =
      if Enum.any?(registrations, &has_nullable_marker?/1) and
           not supports_nullable_marker?(channel) do
        build_registrations(groups, event_store, migrators, false)
      else
        registrations
      end

    request =
      struct(RegisterEventTypesRequest,
        EventStore: event_store,
        Types: registrations,
        DisableValidation: false
      )

    case EventTypes.Stub.register_event_types(channel, request) do
      {:ok, envelope} ->
        with {:ok, _} <- WireResult.unwrap(envelope), do: :ok

      {:error, reason} ->
        {:error, reason}
    end
  rescue
    error in EventPropertyDefaults.InvalidDefault -> {:error, error}
  end

  defp build_registrations(groups, event_store, migrators, nullable_formats?) do
    Enum.map(groups, fn {_event_type_id, modules} ->
      build_registration(modules, event_store, migrators, nullable_formats?)
    end)
  end

  defp has_nullable_marker?(registration) do
    Enum.any?(registration."Generations", fn gen ->
      String.contains?(gen."Schema", ~s("format":"?"))
    end)
  end

  # Query the registration channel, not an append channel or a cached server version.
  # A missing RPC, failed probe or unknown version leaves registration on the legacy schema.
  defp supports_nullable_marker?(channel) do
    with {:ok, %{Version: text}} <-
           Server.get_version_info(channel, %Google.Protobuf.Empty{}, timeout: 5_000),
         {:ok, %Version{pre: []} = version} <- Version.parse(text) do
      Version.compare(version, @nullable_marker_since) != :lt
    else
      _ -> false
    end
  end

  @doc """
  Validates a set of event type and migration modules without raising.

  Returns `{:error, exception}` with a `Cratis.Chronicle.Events.MultipleEventTypesWithSameIdFound`
  struct when several modules represent the same generation of the same event type id, or a
  `Cratis.Chronicle.Events.MultipleMigratorsForSameEventTypeGeneration` struct when more than one
  migrator bridges the same pair of generations. Returns `:ok` otherwise.

  The client calls this once at startup, before the first connection attempt: a failure is
  logged and startup continues, unless the `strict_validation: true` client option is set, in
  which case `validate!/2` raises it.
  """
  @spec validate([module()], [module()]) :: :ok | {:error, Exception.t()}
  def validate(event_type_modules, migration_modules \\ []) do
    case duplicate_event_type(event_type_modules) do
      nil -> Migrators.validate(migration_modules)
      exception -> {:error, exception}
    end
  end

  @doc """
  Like `validate/2`, but raises the exception instead of returning it.
  """
  @spec validate!([module()], [module()]) :: :ok
  def validate!(event_type_modules, migration_modules \\ []) do
    case validate(event_type_modules, migration_modules) do
      :ok -> :ok
      {:error, exception} -> raise exception
    end
  end

  # Each generation of an event type must be represented by exactly one module. Returns the
  # exception struct (not raised) so `validate/2` can return it and `validate!/2` can raise it.
  defp duplicate_event_type(event_type_modules) do
    duplicate =
      event_type_modules
      |> Enum.uniq()
      |> Enum.group_by(fn module ->
        {module.__chronicle_event_type__(:id), module.__chronicle_event_type__(:generation)}
      end)
      |> Enum.find(fn {_key, modules} -> length(modules) > 1 end)

    case duplicate do
      nil ->
        nil

      {{event_type_id, generation}, modules} ->
        Cratis.Chronicle.Events.MultipleEventTypesWithSameIdFound.exception(
          event_type_id: event_type_id,
          generation: generation,
          modules: modules
        )
    end
  end

  @doc false
  def build_registration(modules, event_store, migrators),
    do: build_registration(modules, event_store, migrators, true)

  defp build_registration(modules, event_store, migrators, nullable_formats?) do
    sorted_modules = Enum.sort_by(modules, & &1.__chronicle_event_type__(:generation))
    latest_module = List.last(sorted_modules)
    event_type_id = latest_module.__chronicle_event_type__(:id)
    latest_generation = latest_module.__chronicle_event_type__(:generation)

    generation_definitions =
      sorted_modules
      |> Enum.map(fn module ->
        struct(EventTypeGenerationDefinition,
          Generation: module.__chronicle_event_type__(:generation),
          PropertyDefaults: EventPropertyDefaults.collect(module),
          Schema: generate_schema(module, nullable_formats?)
        )
      end)
      |> append_unknown_generations(Migrators.generations_for(migrators, event_type_id))

    migration_definitions =
      migrators
      |> Migrators.for_event_type(event_type_id)
      |> Enum.map(fn migration_module ->
        definition = Migrators.definition_for(migration_module)

        struct(EventTypeMigrationDefinition,
          FromGeneration: definition.from_generation,
          ToGeneration: definition.to_generation,
          UpcastJmesPath: definition.upcast_jmes_path,
          DowncastJmesPath: definition.downcast_jmes_path
        )
      end)

    struct(EventTypeRegistration,
      Type:
        struct(EventType,
          Id: event_type_id,
          Generation: latest_generation,
          Tombstone: latest_module.__chronicle_event_type__(:tombstone)
        ),
      Visibility: visibility(modules),
      Schema: generate_schema(latest_module, nullable_formats?),
      Generations: generation_definitions,
      Migrations: migration_definitions,
      EventStore: event_store
    )
  end

  defp append_unknown_generations(generation_definitions, generations) do
    generation_definitions ++
      Enum.flat_map(generations, fn generation ->
        case Enum.any?(generation_definitions, &generation_definition_matches?(&1, generation)) do
          true ->
            []

          false ->
            [
              struct(EventTypeGenerationDefinition,
                Generation: generation,
                Schema: @unknown_generation_schema
              )
            ]
        end
      end)
  end

  defp generation_definition_matches?(definition, generation) do
    case Map.get(definition, :Generation, Map.get(definition, :generation)) do
      ^generation -> true
      _ -> false
    end
  end

  # Event content is serialized as camelCase, so the schema uses camelCase keys.
  # PII-adorned fields carry compliance metadata into the schema.
  defp generate_schema(module, nullable_formats?) do
    schema =
      JsonSchemaGenerator.generate(module,
        key_transform: :camel,
        nullable_formats: nullable_formats?
      )

    case module.__chronicle_event_type__(:compensation_for) do
      nil ->
        schema

      compensated ->
        # Compensation metadata is a schema extension (`compensationFor`: the compensated
        # event type id), the same key the .NET client's [CompensationFor<T>] writes.
        schema
        |> Jason.decode!()
        |> Map.put("compensationFor", compensated.__chronicle_event_type__(:id))
        |> Jason.encode!()
    end
  end

  # The registration-level metadata of an event type: tombstone and visibility.
  defp visibility(modules) do
    if Enum.any?(modules, & &1.__chronicle_event_type__(:public)), do: :Public, else: :Unspecified
  end
end
