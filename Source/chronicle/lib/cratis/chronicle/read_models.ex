# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.ReadModels do
  @moduledoc """
  Idiomatic Elixir interface for Chronicle read models.

  Read models are the query side of Chronicle. They are produced by projections
  and reducers and can be queried in two complementary ways:

  - `get/3`, `get_instance_by_id/3`, `all/2`, and `get_instances/2` replay the
    configured event sequence in the same style as the C# and TypeScript
    `IReadModels` APIs.
  - `query/2` queries the materialized read-model container directly for paging
    and occurrence-oriented inspection.

  The module also exposes helper queries for metadata and history:

  - `snapshots/3` / `get_snapshots_by_id/3`
  - `occurrences/2` / `get_occurrences/2`
  - `definitions/1` / `get_definitions/1`

  ## Common options

  Most functions accept these options:

  - `:client` — the client name (default: `Cratis.Chronicle.Client`)
  - `:namespace` — overrides the client's configured namespace
  - `:event_sequence_id` — event sequence identifier (default: `"event-log"`)

  ## Single instance lookup

      {:ok, account} = Cratis.Chronicle.ReadModels.get(MyApp.ReadModels.Account, "account-1")
      {:ok, account} = Cratis.Chronicle.ReadModels.get_instance_by_id(MyApp.ReadModels.Account, "account-1")

  Use `:session_id` when reading from a dehydrated or session-specific projection:

      {:ok, account} =
        Cratis.Chronicle.ReadModels.get_instance_by_id(
          MyApp.ReadModels.Account,
          "account-1",
          session_id: "session-42"
        )

  ## Replay all instances

      {:ok, accounts} = Cratis.Chronicle.ReadModels.all(MyApp.ReadModels.Account)
      {:ok, accounts} = Cratis.Chronicle.ReadModels.get_instances(MyApp.ReadModels.Account, event_count: 500)

  ## Query the materialized container

      {:ok, result} = Cratis.Chronicle.ReadModels.query(MyApp.ReadModels.Account, page: 1, page_size: 25)

      result.instances
      result.total_count

  ## Query metadata and history

      {:ok, snapshots} = Cratis.Chronicle.ReadModels.snapshots(MyApp.ReadModels.Account, "account-1")
      {:ok, occurrences} = Cratis.Chronicle.ReadModels.occurrences(MyApp.ReadModels.Account)
      {:ok, definitions} = Cratis.Chronicle.ReadModels.definitions()
  """

  defmodule QueryResult do
    @moduledoc """
    Result returned by `Cratis.Chronicle.ReadModels.query/2`.
    """

    @enforce_keys [:instances, :total_count, :page, :page_size]
    defstruct instances: [], total_count: 0, page: 0, page_size: 50

    @type t :: %__MODULE__{
            instances: [struct()],
            total_count: non_neg_integer(),
            page: pos_integer(),
            page_size: pos_integer()
          }
  end

  defmodule Snapshot do
    @moduledoc """
    Historical snapshot returned by `Cratis.Chronicle.ReadModels.snapshots/3`.
    """

    @enforce_keys [:read_model, :events, :occurred, :correlation_id]
    defstruct read_model: nil, events: [], occurred: nil, correlation_id: nil

    @type t :: %__MODULE__{
            read_model: struct() | nil,
            events: [map()],
            occurred: DateTime.t() | String.t() | nil,
            correlation_id: term()
          }
  end

  defmodule Occurrence do
    @moduledoc """
    Metadata describing a replay occurrence for a read model.
    """

    @enforce_keys [
      :observer_id,
      :occurred,
      :identifier,
      :generation,
      :container_name,
      :revert_container_name
    ]
    defstruct observer_id: nil,
              occurred: nil,
              identifier: nil,
              generation: 1,
              container_name: nil,
              revert_container_name: nil

    @type t :: %__MODULE__{
            observer_id: String.t() | nil,
            occurred: DateTime.t() | String.t() | nil,
            identifier: String.t() | nil,
            generation: non_neg_integer(),
            container_name: String.t() | nil,
            revert_container_name: String.t() | nil
          }
  end

  defmodule Definition do
    @moduledoc """
    Read-model definition metadata returned by `Cratis.Chronicle.ReadModels.definitions/1`.
    """

    @type observer_type :: :not_set | :reducer | :projection
    @type owner :: :none | :client | :server
    @type source :: :unknown | :code | :user

    @enforce_keys [
      :identifier,
      :generation,
      :container_name,
      :display_name,
      :schema,
      :indexes,
      :observer_type,
      :observer_identifier,
      :owner,
      :source,
      :sink
    ]
    defstruct identifier: nil,
              generation: 1,
              container_name: nil,
              display_name: nil,
              schema: nil,
              indexes: [],
              observer_type: :not_set,
              observer_identifier: nil,
              owner: :none,
              source: :unknown,
              sink: %{}

    @type t :: %__MODULE__{
            identifier: String.t() | nil,
            generation: non_neg_integer(),
            container_name: String.t() | nil,
            display_name: String.t() | nil,
            schema: String.t() | nil,
            indexes: [String.t()],
            observer_type: observer_type(),
            observer_identifier: String.t() | nil,
            owner: owner(),
            source: source(),
            sink: map()
          }
  end

  defmodule Changeset do
    @moduledoc """
    A live read-model change delivered to a subscriber of `Cratis.Chronicle.ReadModels.watch/2`.
    """

    @type change_type :: :added | :modified | :removed

    @enforce_keys [:model_key, :read_model, :removed, :change_type, :event_sequence_number]
    defstruct model_key: nil,
              read_model: nil,
              removed: false,
              subscribed: false,
              change_type: :added,
              event_sequence_number: 0,
              occurred: nil,
              correlation_id: nil

    @type t :: %__MODULE__{
            model_key: String.t() | nil,
            read_model: struct() | nil,
            removed: boolean(),
            subscribed: boolean(),
            change_type: change_type(),
            event_sequence_number: non_neg_integer(),
            occurred: DateTime.t() | String.t() | nil,
            correlation_id: term()
          }
  end

  defmodule ObserveError do
    @moduledoc """
    Raised by `Cratis.Chronicle.ReadModels.observe_stream/2` when the underlying kernel stream fails.
    """

    defexception [:model, :reason]

    @impl true
    def message(%__MODULE__{model: model, reason: reason}) do
      "Observation of #{inspect(model)} ended: #{inspect(reason)}"
    end
  end

  alias Cratis.Chronicle.Contracts.ReadModels.{
    DehydrateSessionRequest,
    GetAllInstancesRequest,
    GetDefinitionsRequest,
    GetInstanceByKeyRequest,
    GetInstancesRequest,
    GetOccurrencesRequest,
    MaterializedReadModels,
    ObserveInstancesRequest,
    ReadModelType,
    ReadModels,
    WatchRequest
  }

  alias Cratis.Chronicle.Contracts.ReadModelExplorer.{
    AllSnapshotsForReadModelRequest,
    ReadModelExplorer
  }

  alias Cratis.Chronicle.Contracts.Compliance.{
    ReleaseRequest,
    Compliance
  }

  alias Cratis.Chronicle.Connections.Connection
  alias Cratis.Chronicle.ReadModels.Resilience
  alias Cratis.Chronicle.Schemas.JsonSchemaGenerator
  alias Cratis.Chronicle.WireResult

  @event_log_id "event-log"
  @unlimited_event_count 18_446_744_073_709_551_615
  # The kernel skips page * page_size instances, so page 0 is the first page.
  @default_page 0
  @default_page_size 50
  @default_max_scan 10_000

  @doc """
  Fetches a read model instance by key.

  This is the short alias for `get_instance_by_id/3`.

  ## Options

    * `:client` — the client name (default: `Cratis.Chronicle.Client`)
    * `:namespace` — overrides the client's default namespace
    * `:event_sequence_id` — event sequence identifier (default: `"event-log"`)
    * `:session_id` — optional read-model session identifier

  Returns `{:ok, model_struct}` on success, or `{:ok, nil}` if no instance was found.
  """
  @spec get(module(), String.t(), keyword()) :: {:ok, struct() | nil} | {:error, term()}
  def get(model_module, key, opts \\ []), do: get_instance_by_id(model_module, key, opts)

  @doc """
  Fetches a read model instance by key.

  Mirrors the `getInstanceById()` naming used by the Chronicle C# and TypeScript
  clients while returning idiomatic Elixir tuples.

  Accepts the options of `get/3`, plus `:event_source_type`, `:event_stream_type`,
  `:event_stream_id` and `:event_source_id` to narrow the lookup to a specific event stream
  instead of the whole event source (used internally by `Cratis.Chronicle.ReadModels.DecisionReads`).
  """
  @spec get_instance_by_id(module(), String.t(), keyword()) ::
          {:ok, struct() | nil} | {:error, term()}
  def get_instance_by_id(model_module, key, opts \\ []) do
    case get_instance_by_key_raw(model_module, key, opts) do
      {:ok, %{instance: instance}} -> {:ok, instance}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc false
  # Underlies get_instance_by_id/3 and Cratis.Chronicle.ReadModels.DecisionReads: fetches a read model
  # instance together with the wire metadata (`LastHandledEventSequenceNumber`, `StreamScoped`)
  # a decision read needs and get_instance_by_id/3 discards. `:event_source_type`,
  # `:event_stream_type`, `:event_stream_id` and `:event_source_id` narrow the lookup to a
  # specific event stream; omitted they default to "" (unscoped), exactly as before this existed.
  @spec get_instance_by_key_raw(module(), String.t(), keyword()) ::
          {:ok,
           %{
             instance: struct() | nil,
             last_handled: non_neg_integer(),
             stream_scoped: boolean()
           }}
          | {:error, term()}
  def get_instance_by_key_raw(model_module, key, opts \\ []) do
    with {:ok, channel, config} <- resolve_channel(opts) do
      namespace = Keyword.get(opts, :namespace, config.namespace)
      model_id = read_model_id(model_module)
      event_sequence_id = Keyword.get(opts, :event_sequence_id, @event_log_id)
      session_id = Keyword.get(opts, :session_id, "")

      request =
        struct(GetInstanceByKeyRequest,
          EventStore: config.event_store,
          Namespace: namespace,
          ReadModelIdentifier: model_id,
          EventSequenceId: event_sequence_id,
          ReadModelKey: key,
          SessionId: session_id,
          EventSourceType: Keyword.get(opts, :event_source_type, ""),
          EventStreamType: Keyword.get(opts, :event_stream_type, ""),
          EventStreamId: Keyword.get(opts, :event_stream_id, ""),
          EventSourceId: Keyword.get(opts, :event_source_id, "")
        )

      case Resilience.read(config, channel, {:get_instance_by_key, request}) do
        {:ok, response} ->
          instance =
            case Map.get(response, :ReadModel, "") do
              json when json in ["", nil, "null"] -> nil
              json -> decode_model(model_module, json)
            end

          released =
            if instance != nil and reducer_backed?(model_module, config) do
              release_instance(instance, model_module, channel, config.event_store, namespace)
            else
              instance
            end

          {:ok,
           %{
             instance: released,
             last_handled: Map.get(response, :LastHandledEventSequenceNumber, 0),
             stream_scoped: Map.get(response, :StreamScoped, false)
           }}

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  @doc """
  Replays and returns all instances for a read model.

  This is the short alias for `get_instances/2`.

  ## Options

    * `:client` — the client name (default: `Cratis.Chronicle.Client`)
    * `:namespace` — overrides the client's default namespace
    * `:event_sequence_id` — event sequence identifier (default: `"event-log"`)
    * `:event_count` — maximum number of events to process (default: unlimited)
  """
  @spec all(module(), keyword()) :: {:ok, [struct()]} | {:error, term()}
  def all(model_module, opts \\ []), do: get_instances(model_module, opts)

  @doc """
  Replays and returns all instances for a read model.

  This matches the Chronicle `getInstances()` naming used in the C# and
  TypeScript clients.
  """
  @spec get_instances(module(), keyword()) :: {:ok, [struct()]} | {:error, term()}
  def get_instances(model_module, opts \\ []) do
    with {:ok, channel, config} <- resolve_channel(opts) do
      namespace = Keyword.get(opts, :namespace, config.namespace)
      model_id = read_model_id(model_module)
      event_sequence_id = Keyword.get(opts, :event_sequence_id, @event_log_id)
      event_count = Keyword.get(opts, :event_count, @unlimited_event_count)

      request =
        struct(GetAllInstancesRequest,
          EventStore: config.event_store,
          Namespace: namespace,
          ReadModelIdentifier: model_id,
          EventSequenceId: event_sequence_id,
          EventCount: event_count
        )

      case Resilience.read(config, channel, {:get_all_instances, request}) do
        {:ok, response} ->
          instances = decode_models(model_module, Map.get(response, :Instances, []))

          if reducer_backed?(model_module, config) do
            {:ok,
             Enum.map(instances, fn i ->
               release_instance(i, model_module, channel, config.event_store, namespace)
             end)}
          else
            {:ok, instances}
          end

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  @doc """
  Queries the materialized read-model container directly.

  This complements the replay-oriented `all/2` and `get_instances/2` helpers.
  Use it when you need paging or want to inspect a specific replay occurrence.

  ## Options

    * `:client` — the client name (default: `Cratis.Chronicle.Client`)
    * `:namespace` — overrides the client's default namespace
    * `:occurrence` — optional occurrence/container name for a replayed read model
    * `:page` — zero-based page number (default: `0`, the first page)
    * `:page_size` — page size (default: `50`)
    * `:filter` — keeps only matching instances: a keyword list of `field: condition` pairs, all
      of which must match. A condition is a value (equality) or one of `{:gt, v}`, `{:gte, v}`,
      `{:lt, v}`, `{:lte, v}`, `{:ne, v}`, `{:in, [v]}` or `{:contains, v}` (substring of a
      string, member of a list). An unknown field returns `{:error, {:unknown_field, field}}`.
    * `:sort` — `field` or `{field, :asc | :desc}`; applied with `:filter` (see below)
    * `:max_scan` — with `:filter`/`:sort`, the most instances to examine (default: `10_000`)

  ## Filtering is applied by the client

  The Chronicle query contract pages materialized instances but cannot filter or sort them, so
  `:filter` and `:sort` page through the read model and evaluate in the client. `total_count`
  then counts the *matching* instances. That is correct and convenient for read models of
  modest size; a read model larger than `:max_scan` returns
  `{:error, {:scan_limit_exceeded, max_scan}}` rather than a silently partial answer. Use
  `:occurrence`/paging without a filter, or a purpose-built projection, for large data.

      Cratis.Chronicle.ReadModels.query(MyApp.ReadModels.Entry,
        filter: [schema_id: "invoice", amount: {:gt, 100}],
        sort: {:amount, :desc},
        page_size: 20
      )
  """
  @spec query(module(), keyword()) :: {:ok, QueryResult.t()} | {:error, term()}
  def query(model_module, opts \\ []) do
    if Keyword.has_key?(opts, :filter) or Keyword.has_key?(opts, :sort) do
      filtered_query(model_module, opts)
    else
      do_query(model_module, opts)
    end
  end

  defp filtered_query(model_module, opts) do
    page = non_negative_integer_option(opts, :page, @default_page)
    page_size = positive_integer_option(opts, :page_size, @default_page_size)
    max_scan = positive_integer_option(opts, :max_scan, @default_max_scan)
    filter = Keyword.get(opts, :filter, [])
    sort = Keyword.get(opts, :sort)

    with :ok <- validate_filter_fields(model_module, filter, sort),
         {:ok, instances} <- scan_instances(model_module, opts, max_scan) do
      matching =
        instances
        |> Cratis.Chronicle.ReadModels.Filter.apply(filter)
        |> Cratis.Chronicle.ReadModels.Filter.sort(sort)

      {:ok,
       %QueryResult{
         instances: matching |> Enum.drop(page * page_size) |> Enum.take(page_size),
         total_count: length(matching),
         page: page,
         page_size: page_size
       }}
    end
  end

  defp validate_filter_fields(model_module, filter, sort) do
    known = model_module.__struct__() |> Map.keys()

    sort_field =
      case sort do
        {field, _direction} -> field
        field -> field
      end

    Enum.find_value(Keyword.keys(filter) ++ List.wrap(sort_field), :ok, fn field ->
      if field in known, do: nil, else: {:error, {:unknown_field, field}}
    end)
  end

  defp scan_instances(model_module, opts, max_scan) do
    scan_page_size = min(max_scan, 500)

    Stream.iterate(0, &(&1 + 1))
    |> Enum.reduce_while({:ok, []}, fn page, {:ok, acc} ->
      scan_opts =
        Keyword.merge(opts, page: page, page_size: scan_page_size)
        |> Keyword.drop([:filter, :sort])

      case do_query(model_module, scan_opts) do
        {:ok, %QueryResult{instances: instances, total_count: total}} ->
          acc = acc ++ instances

          cond do
            total > max_scan -> {:halt, {:error, {:scan_limit_exceeded, max_scan}}}
            instances == [] or length(acc) >= total -> {:halt, {:ok, acc}}
            true -> {:cont, {:ok, acc}}
          end

        {:error, reason} ->
          {:halt, {:error, reason}}
      end
    end)
  end

  defp do_query(model_module, opts) do
    with {:ok, channel, config} <- resolve_channel(opts) do
      namespace = Keyword.get(opts, :namespace, config.namespace)
      model_id = read_model_id(model_module)
      occurrence = Keyword.get(opts, :occurrence, "")
      page = non_negative_integer_option(opts, :page, @default_page)
      page_size = positive_integer_option(opts, :page_size, @default_page_size)

      request =
        struct(GetInstancesRequest,
          EventStore: config.event_store,
          Namespace: namespace,
          ReadModel: model_id,
          Occurrence: occurrence,
          Page: page,
          PageSize: page_size
        )

      case Resilience.read(config, channel, {:get_instances, request}) do
        {:ok, response} ->
          instances = decode_models(model_module, Map.get(response, :Instances, []))

          released =
            if reducer_backed?(model_module, config) do
              Enum.map(instances, fn i ->
                release_instance(i, model_module, channel, config.event_store, namespace)
              end)
            else
              instances
            end

          {:ok,
           %QueryResult{
             instances: released,
             total_count: Map.get(response, :TotalCount, 0),
             page: Map.get(response, :Page, page),
             page_size: Map.get(response, :PageSize, page_size)
           }}

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  @doc """
  Returns historical snapshots for a read model instance.

  Snapshots group the projected state together with the event batch that caused
  it, making this useful for troubleshooting projections and reducers.

  ## Options

    * `:client` — the client name (default: `Cratis.Chronicle.Client`)
    * `:namespace` — overrides the client's default namespace
    * `:event_sequence_id` — event sequence identifier (default: `"event-log"`)
  """
  @spec snapshots(module(), String.t(), keyword()) :: {:ok, [Snapshot.t()]} | {:error, term()}
  def snapshots(model_module, key, opts \\ []), do: get_snapshots_by_id(model_module, key, opts)

  @doc """
  Returns historical snapshots for a read model instance.

  This mirrors the `getSnapshotsById()` naming from the Chronicle C# and
  TypeScript clients.
  """
  @spec get_snapshots_by_id(module(), String.t(), keyword()) ::
          {:ok, [Snapshot.t()]} | {:error, term()}
  def get_snapshots_by_id(model_module, key, opts \\ []) do
    with {:ok, channel, config} <- resolve_channel(opts) do
      namespace = Keyword.get(opts, :namespace, config.namespace)
      model_id = read_model_id(model_module)
      event_sequence_id = Keyword.get(opts, :event_sequence_id, @event_log_id)

      request =
        struct(AllSnapshotsForReadModelRequest,
          EventStore: config.event_store,
          Namespace: namespace,
          ReadModel: model_id,
          EventSequenceId: event_sequence_id,
          ReadModelKey: key,
          Grouping: ""
        )

      resilient_result =
        with {:ok, envelope} <-
               call_resilient(config, fn ->
                 ReadModelExplorer.Stub.all_snapshots_for_read_model(
                   channel,
                   request,
                   Cratis.Chronicle.Connections.CallDeadline.opts(
                     ReadModelExplorer.Stub,
                     :all_snapshots_for_read_model
                   )
                 )
               end) do
          WireResult.unwrap(envelope)
        end

      case resilient_result do
        {:ok, data} ->
          snapshots =
            (data || [])
            |> Enum.map(&decode_snapshot(model_module, &1))

          released_snapshots =
            if reducer_backed?(model_module, config) do
              Enum.map(snapshots, fn snapshot ->
                released_model =
                  release_instance(
                    snapshot.read_model,
                    model_module,
                    channel,
                    config.event_store,
                    namespace
                  )

                %{snapshot | read_model: released_model}
              end)
            else
              snapshots
            end

          {:ok, released_snapshots}

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  @doc """
  Returns replay occurrences for a read model.

  Occurrences represent replayed or rebuilt versions of a read model and are
  useful when inspecting rebuilds or alternative containers.

  ## Options

    * `:client` — the client name (default: `Cratis.Chronicle.Client`)
    * `:namespace` — overrides the client's default namespace
  """
  @spec occurrences(module(), keyword()) :: {:ok, [Occurrence.t()]} | {:error, term()}
  def occurrences(model_module, opts \\ []), do: get_occurrences(model_module, opts)

  @doc """
  Returns replay occurrences for a read model.
  """
  @spec get_occurrences(module(), keyword()) :: {:ok, [Occurrence.t()]} | {:error, term()}
  def get_occurrences(model_module, opts \\ []) do
    with {:ok, channel, config} <- resolve_channel(opts) do
      namespace = Keyword.get(opts, :namespace, config.namespace)
      model_id = read_model_id(model_module)

      request =
        struct(GetOccurrencesRequest,
          EventStore: config.event_store,
          Namespace: namespace,
          Type: struct(ReadModelType, Identifier: model_id, Generation: 1)
        )

      case ReadModels.Stub.get_occurrences(
             channel,
             request,
             Cratis.Chronicle.Connections.CallDeadline.opts(ReadModels.Stub, :get_occurrences)
           ) do
        {:ok, response} ->
          occurrences =
            Map.get(response, :Occurrences, [])
            |> Enum.map(&decode_occurrence/1)

          {:ok, occurrences}

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  @doc """
  Returns the registered read-model definitions for the current event store.

  This is useful for tooling, diagnostics, and documentation scenarios where you
  want to inspect the schema and owning observer for each read model.

  ## Options

    * `:client` — the client name (default: `Cratis.Chronicle.Client`)
  """
  @spec definitions(keyword()) :: {:ok, [Definition.t()]} | {:error, term()}
  def definitions(opts \\ []), do: get_definitions(opts)

  @doc """
  Returns the registered read-model definitions for the current event store.
  """
  @spec get_definitions(keyword()) :: {:ok, [Definition.t()]} | {:error, term()}
  def get_definitions(opts \\ []) do
    with {:ok, channel, config} <- resolve_channel(opts) do
      request = struct(GetDefinitionsRequest, EventStore: config.event_store)

      case ReadModels.Stub.get_definitions(
             channel,
             request,
             Cratis.Chronicle.Connections.CallDeadline.opts(ReadModels.Stub, :get_definitions)
           ) do
        {:ok, response} ->
          definitions =
            Map.get(response, :ReadModels, [])
            |> Enum.map(&decode_definition/1)

          {:ok, definitions}

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  @doc """
  Watches a read model for live changes.

  Mirrors the C# and TypeScript clients' `Watch<TReadModel>()`, which returns an
  `IObservable`/async-iterable of live changesets. Elixir has no equivalent
  built-in, so this follows the same message-based subscription idiom as
  `Cratis.Chronicle.Connections.Lifecycle.subscribe/1`: the calling process receives a
  `{:chronicle_read_model_changed, model_module, %Cratis.Chronicle.ReadModels.Changeset{}}`
  message for every change (added/modified/removed, for any instance of the
  read model), until `unwatch/1` is called.

  On a stream failure, the calling process receives
  `{:chronicle_read_model_watch_error, model_module, reason}` and the watch ends;
  call `watch/2` again to resume.

  Returns `{:ok, watcher}`, where `watcher` identifies the background watch
  process — pass it to `unwatch/1` to stop.

  ## Options

    * `:client` — the client name (default: `Cratis.Chronicle.Client`)
    * `:namespace` — overrides the client's default namespace
    * `:event_sequence_id` — event sequence identifier (default: `"event-log"`)
  """
  @spec watch(module(), keyword()) :: {:ok, pid()} | {:error, term()}
  def watch(model_module, opts \\ []) do
    with {:ok, channel, config} <- resolve_channel(opts) do
      namespace = Keyword.get(opts, :namespace, config.namespace)
      model_id = read_model_id(model_module)
      event_sequence_id = Keyword.get(opts, :event_sequence_id, @event_log_id)

      request =
        struct(WatchRequest,
          EventStore: config.event_store,
          Namespace: namespace,
          ReadModelIdentifier: model_id,
          EventSequenceId: event_sequence_id
        )

      subscriber = self()

      {:ok, pid} =
        Task.start(fn -> watch_loop(channel, request, model_module, subscriber) end)

      monitor_subscriber(subscriber, pid)

      {:ok, pid}
    end
  end

  @doc """
  Stops a subscription started by `watch/2`.
  """
  @spec unwatch(pid()) :: :ok
  def unwatch(watcher) when is_pid(watcher) do
    Process.exit(watcher, :shutdown)
    :ok
  end

  @doc """
  Subscribes the calling process to a **shared** watch for a read model, established once per
  `{namespace, read model, event sequence}` and reused by every subscriber of that key, instead
  of opening a new kernel stream per call the way `watch/2` does.

  Sends the calling process the same messages as `watch/2`
  (`{:chronicle_read_model_changed, model_module, changeset}`), plus two the shared watcher adds:

    * `{:chronicle_read_model_watch_ended, model_module, reason}` — the shared stream failed; every
      subscriber gets this once, and the watcher reconnects on its own with exponential backoff
      (500 ms up to 30 s). Changes that happen while the stream is down are not replayed.
    * `{:chronicle_read_model_watch_resumed, model_module}` — the stream reconnected.

  Returns `{:ok, watcher}` — pass it to `unsubscribe/1` to stop. The subscription also ends, and the
  stream closes once no subscriber is left, when the subscribing process exits.

  ## Options

    * `:client` — the client name (default: `Cratis.Chronicle.Client`)
    * `:namespace` — overrides the client's default namespace
    * `:event_sequence_id` — event sequence identifier (default: `"event-log"`)
  """
  @spec subscribe(module(), keyword()) :: {:ok, pid()} | {:error, term()}
  def subscribe(model_module, opts \\ []),
    do: Cratis.Chronicle.ReadModels.Watchers.subscribe(model_module, opts)

  @doc """
  Stops a subscription started by `subscribe/2`.
  """
  @spec unsubscribe(pid()) :: :ok
  def unsubscribe(watcher) when is_pid(watcher),
    do: Cratis.Chronicle.ReadModels.Watchers.unsubscribe(watcher)

  @doc """
  Observes a collection of read model instances: the calling process receives the page of
  instances now, and again every time it changes. Mirrors .NET's `ObserveInstances<T>()`.

  Messages (`result` is a `Cratis.Chronicle.ReadModels.QueryResult`):

      {:chronicle_read_model_instances, MyApp.ReadModels.AccountInfo, result}
      {:chronicle_read_model_observe_error, MyApp.ReadModels.AccountInfo, reason}

  After an error message the observation has ended; call `observe/2` again to resume. Stop it
  with `unobserve/1`. The observer also ends when the subscribing process exits.

  ## Options

    * `:client` - the client name (default: `Cratis.Chronicle.Client`)
    * `:namespace` - overrides the client's default namespace
    * `:occurrence` - observe a specific occurrence of a replayed read model
    * `:page` / `:page_size` - the page to observe (defaults `0` / `50`)
    * `:filter` - keeps only matching instances in each delivered page; same shape as `query/2`'s
      `:filter`. An unknown field returns `{:error, {:unknown_field, field}}`.
    * `:sort` - sorts the instances in each delivered page; same shape as `query/2`'s `:sort`.
  """
  @spec observe(module(), keyword()) :: {:ok, pid()} | {:error, term()}
  def observe(model_module, opts \\ []) do
    filter = Keyword.get(opts, :filter, [])
    sort = Keyword.get(opts, :sort)

    with :ok <- validate_filter_fields(model_module, filter, sort),
         {:ok, channel, config} <- resolve_channel(opts) do
      page = non_negative_integer_option(opts, :page, @default_page)
      page_size = positive_integer_option(opts, :page_size, @default_page_size)

      request =
        struct(ObserveInstancesRequest,
          EventStore: config.event_store,
          Namespace: Keyword.get(opts, :namespace, config.namespace),
          ReadModel: read_model_id(model_module),
          Occurrence: Keyword.get(opts, :occurrence, ""),
          Page: page,
          PageSize: page_size
        )

      subscriber = self()

      {:ok, pid} =
        Task.start(fn ->
          observe_loop(channel, request, model_module, subscriber, filter, sort)
        end)

      monitor_subscriber(subscriber, pid)

      {:ok, pid}
    end
  end

  @doc "Stops an observation started by `observe/2`."
  @spec unobserve(pid()) :: :ok
  def unobserve(observer) when is_pid(observer) do
    Process.exit(observer, :shutdown)
    :ok
  end

  @doc """
  Returns a `Stream` of `Cratis.Chronicle.ReadModels.QueryResult` built on `observe/2`: the current page,
  and again every time it changes. Ends the underlying observation when the stream is done
  (including when the consuming process stops iterating it), and raises
  `Cratis.Chronicle.ReadModels.ObserveError` if the kernel stream fails.

  Accepts the same options as `observe/2`.

      MyApp.ReadModels.AccountInfo
      |> Cratis.Chronicle.ReadModels.observe_stream(page_size: 25)
      |> Enum.each(fn result -> IO.inspect(result.instances) end)
  """
  @spec observe_stream(module(), keyword()) :: Enumerable.t()
  def observe_stream(model_module, opts \\ []) do
    Stream.resource(
      fn ->
        case observe(model_module, opts) do
          {:ok, pid} -> pid
          {:error, reason} -> raise ObserveError, model: model_module, reason: reason
        end
      end,
      fn pid ->
        receive do
          {:chronicle_read_model_instances, ^model_module, result} ->
            {[result], pid}

          {:chronicle_read_model_observe_error, ^model_module, reason} ->
            raise ObserveError, model: model_module, reason: reason
        end
      end,
      &unobserve/1
    )
  end

  defp observe_loop(channel, request, model_module, subscriber, filter, sort) do
    case MaterializedReadModels.Stub.observe_instances(
           channel,
           request,
           Cratis.Chronicle.Connections.CallDeadline.opts(
             MaterializedReadModels.Stub,
             :observe_instances
           )
         ) do
      {:ok, reply_stream} ->
        Enum.each(reply_stream, fn
          {:ok, response} ->
            send(
              subscriber,
              {:chronicle_read_model_instances, model_module,
               decode_observed_page(model_module, request, response, filter, sort)}
            )

          {:error, reason} ->
            send(subscriber, {:chronicle_read_model_observe_error, model_module, reason})
        end)

      {:error, reason} ->
        send(subscriber, {:chronicle_read_model_observe_error, model_module, reason})
    end
  end

  @doc false
  # Decodes one `ObserveInstances` page into a `QueryResult`, applying `:filter`/`:sort` when
  # given. Public (but undocumented) so it can be unit tested without a live stream.
  @spec decode_observed_page(module(), struct(), map(), keyword(), term()) :: QueryResult.t()
  def decode_observed_page(model_module, request, response, filter, sort) do
    instances = decode_models(model_module, Map.get(response, :Instances, []))

    if filter == [] and is_nil(sort) do
      %QueryResult{
        instances: instances,
        total_count: Map.get(response, :TotalCount, 0),
        page: Map.get(response, :Page, Map.get(request, :Page)),
        page_size: Map.get(response, :PageSize, Map.get(request, :PageSize))
      }
    else
      matching =
        instances
        |> Cratis.Chronicle.ReadModels.Filter.apply(filter)
        |> Cratis.Chronicle.ReadModels.Filter.sort(sort)

      %QueryResult{
        instances: matching,
        total_count: length(matching),
        page: Map.get(response, :Page, Map.get(request, :Page)),
        page_size: Map.get(response, :PageSize, Map.get(request, :PageSize))
      }
    end
  end

  defp watch_loop(channel, request, model_module, subscriber) do
    case ReadModels.Stub.watch(
           channel,
           request,
           Cratis.Chronicle.Connections.CallDeadline.opts(ReadModels.Stub, :watch)
         ) do
      {:ok, reply_stream} ->
        Enum.each(reply_stream, fn
          {:ok, changeset} ->
            send(
              subscriber,
              {:chronicle_read_model_changed, model_module,
               decode_changeset(model_module, changeset)}
            )

          {:error, reason} ->
            send(subscriber, {:chronicle_read_model_watch_error, model_module, reason})
        end)

      {:error, reason} ->
        send(subscriber, {:chronicle_read_model_watch_error, model_module, reason})
    end
  end

  # Spawns a lightweight process that kills `worker` once `subscriber` exits, so `watch/2` and
  # `observe/2` stop their background stream when the subscribing process does.
  defp monitor_subscriber(subscriber, worker) do
    Task.start(fn ->
      ref = Process.monitor(subscriber)

      receive do
        {:DOWN, ^ref, :process, ^subscriber, _reason} -> Process.exit(worker, :shutdown)
      end
    end)
  end

  @doc false
  # Decodes a raw `Watch` changeset. Used both by `watch_loop/4` and by the shared
  # `Cratis.Chronicle.ReadModels.Watchers.Watcher` behind `subscribe/2`.
  @spec decode_watch_changeset(module(), term()) :: Changeset.t()
  def decode_watch_changeset(model_module, changeset),
    do: decode_changeset(model_module, changeset)

  defp decode_changeset(model_module, changeset) do
    %Changeset{
      model_key: Map.get(changeset, :ModelKey),
      read_model: decode_model(model_module, Map.get(changeset, :ReadModel, "")),
      removed: Map.get(changeset, :Removed, false),
      subscribed: Map.get(changeset, :Subscribed, false),
      change_type: decode_change_type(Map.get(changeset, :ChangeType, 0)),
      event_sequence_number: Map.get(changeset, :EventSequenceNumber, 0),
      occurred: decode_timestamp(Map.get(changeset, :Occurred)),
      correlation_id: Map.get(changeset, :CorrelationId)
    }
  end

  defp decode_change_type(0), do: :added
  defp decode_change_type(:Added), do: :added
  defp decode_change_type(1), do: :modified
  defp decode_change_type(:Modified), do: :modified
  defp decode_change_type(2), do: :removed
  defp decode_change_type(:Removed), do: :removed
  defp decode_change_type(_), do: :added

  @doc """
  Explicitly cleans up a materialized read-model session.

  Sessions are created implicitly when reading with a `:session_id` (see
  `get_instance_by_id/3`); call this once a session's caller is done with it to
  release the resources Chronicle held for it, rather than waiting for it to
  expire on its own.

  ## Options

    * `:client` — the client name (default: `Cratis.Chronicle.Client`)
    * `:namespace` — overrides the client's default namespace
    * `:event_sequence_id` — event sequence identifier (default: `"event-log"`)
  """
  @spec dehydrate_session(module(), String.t(), String.t(), keyword()) :: :ok | {:error, term()}
  def dehydrate_session(model_module, key, session_id, opts \\ []) do
    with {:ok, channel, config} <- resolve_channel(opts) do
      namespace = Keyword.get(opts, :namespace, config.namespace)
      model_id = read_model_id(model_module)
      event_sequence_id = Keyword.get(opts, :event_sequence_id, @event_log_id)

      request =
        struct(DehydrateSessionRequest,
          EventStore: config.event_store,
          Namespace: namespace,
          ReadModelIdentifier: model_id,
          EventSequenceId: event_sequence_id,
          ReadModelKey: key,
          SessionId: session_id
        )

      case ReadModels.Stub.dehydrate_session(
             channel,
             request,
             Cratis.Chronicle.Connections.CallDeadline.opts(ReadModels.Stub, :dehydrate_session)
           ) do
        {:ok, _response} -> :ok
        {:error, reason} -> {:error, reason}
      end
    end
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

  # Runs a read-model retrieval with connection-aware resilience: it waits for the
  # connection to be registered and transparently retries the transient
  # "reducer is not connected" error the kernel returns during the brief
  # post-connect settle window.
  defp call_resilient(config, fun), do: Resilience.call(Map.get(config, :lifecycle), fun)

  defp read_model_id(model_module), do: model_module.__chronicle_read_model__(:id)

  defp decode_models(module, instances) do
    instances
    |> Enum.map(&decode_model(module, &1))
    |> Enum.reject(&is_nil/1)
  end

  defp decode_model(module, json) when is_binary(json) and json != "" do
    Cratis.Chronicle.Serialization.decode(module, json, :identity)
  end

  defp decode_model(_module, _), do: nil

  defp decode_snapshot(model_module, snapshot) do
    %Snapshot{
      read_model: decode_model(model_module, Map.get(snapshot, :Instance, "")),
      events: Map.get(snapshot, :Events, []),
      occurred: decode_timestamp(Map.get(snapshot, :Occurred)),
      correlation_id: Map.get(snapshot, :CorrelationId)
    }
  end

  defp decode_occurrence(occurrence) do
    type = Map.get(occurrence, :Type, %{})

    %Occurrence{
      observer_id: Map.get(occurrence, :ObserverId),
      occurred: decode_timestamp(Map.get(occurrence, :Occurred)),
      identifier: Map.get(type, :Identifier),
      generation: Map.get(type, :Generation, 1),
      container_name: Map.get(occurrence, :ContainerName),
      revert_container_name: Map.get(occurrence, :RevertContainerName)
    }
  end

  defp decode_definition(definition) when is_map(definition) do
    type = Map.get(definition, :Type, %{})

    %Definition{
      identifier: Map.get(type, :Identifier),
      generation: Map.get(type, :Generation, 1),
      container_name: Map.get(definition, :ContainerName),
      display_name: Map.get(definition, :DisplayName),
      schema: Map.get(definition, :Schema),
      indexes: Enum.map(Map.get(definition, :Indexes, []), &Map.get(&1, :PropertyPath)),
      observer_type: decode_observer_type(Map.get(definition, :ObserverType, 0)),
      observer_identifier: Map.get(definition, :ObserverIdentifier),
      owner: decode_owner(Map.get(definition, :Owner, 0)),
      source: decode_source(Map.get(definition, :Source, 0)),
      sink: Map.get(definition, :Sink, %{})
    }
  end

  defp decode_timestamp(nil), do: nil

  defp decode_timestamp(value) when is_map(value) do
    cond do
      Map.has_key?(value, :Value) -> decode_timestamp_value(Map.get(value, :Value))
      Map.has_key?(value, :value) -> decode_timestamp_value(Map.get(value, :value))
      true -> value
    end
  end

  defp decode_timestamp(value) when is_binary(value), do: decode_timestamp_value(value)
  defp decode_timestamp(value), do: value

  defp decode_timestamp_value(value) when is_binary(value) do
    case DateTime.from_iso8601(value) do
      {:ok, occurred, _offset} -> occurred
      _ -> value
    end
  end

  defp decode_timestamp_value(value), do: value

  defp decode_observer_type(0), do: :not_set
  defp decode_observer_type(1), do: :reducer
  defp decode_observer_type(2), do: :projection
  defp decode_observer_type(_), do: :not_set

  defp decode_owner(0), do: :none
  defp decode_owner(1), do: :client
  defp decode_owner(2), do: :server
  defp decode_owner(_), do: :none

  defp decode_source(0), do: :unknown
  defp decode_source(1), do: :code
  defp decode_source(2), do: :user
  defp decode_source(_), do: :unknown

  defp non_negative_integer_option(opts, key, default) do
    case Keyword.get(opts, key, default) do
      value when is_integer(value) and value >= 0 ->
        value

      value ->
        raise ArgumentError,
              "expected #{inspect(key)} to be a non-negative integer, got: #{inspect(value)}"
    end
  end

  defp positive_integer_option(opts, key, default) do
    case Keyword.get(opts, key, default) do
      value when is_integer(value) and value > 0 ->
        value

      value ->
        raise ArgumentError,
              "expected #{inspect(key)} to be a positive integer, got: #{inspect(value)}"
    end
  end

  # Returns true when the given read model module is owned by a registered reducer.
  # Only reducer-backed read models require client-side compliance release — for
  # projection-backed models the server applies compliance rules before returning data.
  defp reducer_backed?(model_module, config) do
    config
    |> Map.get(:reducers, [])
    |> Enum.any?(fn reducer ->
      function_exported?(reducer, :__chronicle_reducer__, 1) and
        reducer.__chronicle_reducer__(:model) == model_module
    end)
  end

  # Returns true when the model module declares at least one PII field.
  defp has_pii?(model_module) do
    function_exported?(model_module, :__chronicle_pii__, 0) and
      not Enum.empty?(model_module.__chronicle_pii__())
  end

  # Resolves the data subject identifier from a read model instance.
  # Checks the explicit @chronicle_subject field first, then falls back to :id.
  # Returns nil when no usable subject value is found.
  defp resolve_subject(instance, model_module) do
    field =
      if function_exported?(model_module, :__chronicle_read_model__, 1) do
        model_module.__chronicle_read_model__(:subject) || :id
      else
        :id
      end

    case Map.get(instance, field) do
      nil -> nil
      "" -> nil
      value -> to_string(value)
    end
  end

  # Calls the Chronicle compliance Release endpoint to decrypt PII fields in a
  # single read model instance. Returns the original instance on any error.
  defp release_instance(nil, _model_module, _channel, _event_store, _namespace), do: nil

  defp release_instance(instance, model_module, channel, event_store, namespace) do
    if has_pii?(model_module) do
      case resolve_subject(instance, model_module) do
        nil ->
          instance

        subject ->
          schema = JsonSchemaGenerator.generate(model_module, key_transform: :identity)
          payload = instance |> Map.from_struct() |> Jason.encode!()

          request =
            struct(ReleaseRequest,
              EventStore: event_store,
              Namespace: namespace,
              Subject: subject,
              Schema: schema,
              Payload: payload
            )

          case Compliance.Stub.release(
                 channel,
                 request,
                 Cratis.Chronicle.Connections.CallDeadline.opts(Compliance.Stub, :release)
               ) do
            {:ok, response} ->
              if Map.get(response, :HasError, false) do
                instance
              else
                decode_model(model_module, Map.get(response, :Payload, "")) || instance
              end

            {:error, _} ->
              instance
          end
      end
    else
      instance
    end
  end
end
