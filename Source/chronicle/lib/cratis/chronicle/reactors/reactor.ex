# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Reactors.Reactor do
  @moduledoc """
  Behaviour and macro for defining Chronicle reactors.

  Reactors observe events and react to them with side effects — sending emails,
  calling external APIs, updating caches, etc. They run in Chronicle's
  observation pipeline and receive events as they are appended.

  ## Defining a reactor

  Use `Cratis.Chronicle.Reactors.Reactor` in a module and implement the `handle/2` callback with
  one clause per event type. The event types the reactor observes are read from the `%Event{}`
  pattern of each clause's first argument; a catch-all clause (`_event`) observes nothing of its
  own.

      defmodule MyApp.Reactors.NotificationReactor do
        use Cratis.Chronicle.Reactors.Reactor

        @impl true
        def handle(%MyApp.Events.AccountOpened{} = event, _context) do
          # Send welcome email
          MyApp.Mailer.send_welcome(event.owner_name)
          :ok
        end

        def handle(%MyApp.Events.FundsDeposited{} = event, _context) do
          # Notify account holder
          :ok
        end
      end

  ## Options for `use Cratis.Chronicle.Reactors.Reactor`

    * `:id` — a stable string identifier. Derived from the full module name when omitted
      (`MyApp.Reactors.Notifier` becomes `"my-app-reactors-notifier"`); see `Cratis.Chronicle.Ids`.
      Changing it makes Chronicle treat this as a different reactor and resets its observation
      position, so pin it when you rename or move the module.
    * `:middleware` — modules implementing `Cratis.Chronicle.Middleware` that wrap every `handle/2`
      call of this reactor (in addition to application-wide `config :cratis_chronicle, middleware:`)
    * `:once_only` — controls replay (mirrors .NET's `[OnceOnly]`). Reactors are replayable by
      default. `once_only: true` registers the reactor as not replayable
      (`IsNotReplayable: true`), so the kernel never replays it - use it for side effects such as
      sending an email. `once_only: [MyApp.Events.OrderShipped]` keeps the reactor replayable but
      skips the handlers of the listed events while replaying.
    * `:start_at_tail` — `true` makes the reactor begin at the tail of the event sequence the
      first time Chronicle sees it, so it observes only what is appended from then on instead of
      catching up on all history (see "Starting at the tail" below). Defaults to `false`.
    * `:generation_delivery` — `:compatibility` (default) or `:pinned`. See
      "Pinned generation delivery" below.
    * `:batch_size` — bounds for the pages Chronicle delivers: `:max_events`, `:max_bytes` and
      `:max_delay_milliseconds`. Bounds that are not given are left to the Chronicle server.
    * `:runs_in_branch` — a branch name, or a list of them, the reactor runs in (mirrors .NET's
      `[RunsInBranch]`). See "Rehearsals and branches" below.

  ## Rehearsals and branches

  Reactors run in rehearsals like they run in production, with `context.rehearsal` telling which
  rehearsal an event belongs to. A branch is for trying things out without effects, so no
  reactor runs in a branch unless it opts in for the name of the branch:

      use Cratis.Chronicle.Reactors.Reactor, runs_in_branch: ["Simulation", "Forecast"]

  Names are compared exactly. The option applies to the module that uses it only; see
  `Cratis.Chronicle.Branches`.

  ## Batch functions

  Chronicle delivers events in pages, which hold the events of one or more event sources in
  sequence order. `handle/2` is called once per event, event source by event source. A batch
  function is called once per page instead, with every event of the types it observes, so work
  that is cheaper in bulk (one request to a search index) can be done in bulk.

  Declare a batch function with one `@observes` attribute per event type, just before it. It
  takes a `Cratis.Chronicle.Observers.EventBatch`, whose elements are `{event, context}` tuples, and a
  `Cratis.Chronicle.Observers.BatchContext`:

      @observes MyApp.Events.UserRegistered
      @observes MyApp.Events.UserRemoved
      def index(batch, _context) do
        batch
        |> Enum.map(fn
          {%MyApp.Events.UserRegistered{name: name}, ctx} -> {:upsert, ctx.event_source_id, name}
          {%MyApp.Events.UserRemoved{}, ctx} -> {:delete, ctx.event_source_id}
        end)
        |> MyApp.Search.bulk()

        :ok
      end

  A batch function returns `:ok`, the batch after `Cratis.Chronicle.Observers.EventBatch.fail/3` or
  `Cratis.Chronicle.Observers.EventBatch.defer/3` to settle single event sources, or `{:error, reason}`
  (or raises) to fail every event source of the batch at its first event in it. Returning events
  is not supported. A reactor can have batch functions and `handle/2` side by side, but each event
  type reaches exactly one function: the reactor refuses to start otherwise. Order is kept per
  function, not across functions. Middleware wraps `handle/2` only.

  ## Starting at the tail

  A new reactor catches up from the very beginning of the event sequence, as ordinary
  observation, so a reactor whose handlers cause side effects - sending an email, calling an
  external system - acts on every historical event the moment it is deployed. `once_only`
  does not prevent that, because it only excludes replay. `start_at_tail: true` does.

      use Cratis.Chronicle.Reactors.Reactor, start_at_tail: true

  It only affects the first registration: a reactor Chronicle already holds a position for
  keeps it, so the option never skips events after a restart. Changing the module name without
  pinning `:id` makes a new reactor, which starts at the tail again. An explicit replay still
  replays from the beginning. Both the Chronicle server and this client must support it; a server
  that predates it ignores the request and the reactor catches up from the beginning.

  ## Pinned generation delivery

  By default (`:compatibility`), Chronicle upgrades every event to the handled module's own
  generation before delivery, so `handle/2` always sees that generation's shape regardless of
  which generation was actually appended. Set `generation_delivery: :pinned` to receive each
  event exactly as its own generation was appended instead - useful when a handler is written
  against an older generation and must see its original content rather than the upgraded one.
  `context.appended_generation` then tells you which generation was actually appended (`0`
  means unknown - an older kernel, or an event appended outside a registered event source).

  A client-wide default applies to every reactor that doesn't set `:generation_delivery`
  itself: pass `event_generation_delivery: :pinned` to `Cratis.Chronicle.Client`. A reactor's own
  `:generation_delivery` option always wins over the client default.

  With `:pinned`, a reactor that handles two generations of the same event type id has no
  single generation to pin to and raises
  `Cratis.Chronicle.Observers.MultipleGenerationsOfEventTypeInObserver` on start.

  ## Replay

  While the kernel replays a reactor, `context.replaying?` is `true`. Define the optional
  `handle_replay/2` callback to react differently during a replay (mirrors .NET's `[Replay]`):
  when it is defined it is called **instead of** `handle/2` for replayed events.

  > Replay exclusion is not exactly-once delivery. Recovering a failed partition can deliver an
  > event again as an ordinary observation; guard side effects with `context.delivery_id`.

  ## Registering with Cratis.Chronicle.Client

      {Cratis.Chronicle.Client,
        ...
        reactors: [MyApp.Reactors.NotificationReactor]}

  ## Event context

  The second argument to `handle/2` is a `Cratis.Chronicle.Events.EventContext` struct (a map, so
  existing pattern matches on keys such as `:event_source_id` keep working). It carries the
  event type, event source and stream, sequence number, occurred time, event store, namespace,
  correlation id, `:caused_by` identity, causation chain, tags, hash and subject, plus a
  stable `:delivery_id` for building idempotency keys (the same value on every redelivery of
  the same event to this reactor).

  ## Return values

  `handle/2` must return one of:

    * `:ok` — success, no side effect.
    * `{:error, reason}` — failure. Reported back to Chronicle as a failed
      partition, which can be retried or replayed.
    * `{:ok, event_or_events}` — success, with one or more events to append as
      a side effect. `event_or_events` may be:
      * a single event struct — appended to the triggering event source id.
      * a list of event structs — appended atomically (single append-many) to
        the triggering event source id.
      * a `Cratis.Chronicle.EventSequences.EventForEventSourceId` struct — appended to
        its own explicit event source id.
      * a list of `EventForEventSourceId` structs (optionally mixed with bare
        event structs, which are then targeted at the triggering event source
        id) — appended atomically across all their (possibly different) event
        source ids.

  If appending a side effect fails, `handle/2`'s overall result becomes
  `{:error, reason}` — reported the same way as a plain `{:error, reason}` return.

  ## Replay lifecycle (optional)

  Implement any of `on_replay_begin/0`, `on_replay_end/0`,
  `on_partition_replay_begin/1`, `on_partition_replay_end/1` to be notified when
  Chronicle starts or finishes replaying this reactor — either as a whole, or
  for a single partition (event source). All four are optional; implement only
  the ones you need.

      @impl true
      def on_replay_begin, do: Logger.info("Replay starting")

      @impl true
      def on_replay_end, do: Logger.info("Replay finished")

  These are notifications, not events to handle — they run outside the normal
  `handle/2` dispatch, are not subject to failed-partition tracking, and a
  raised exception is logged and swallowed rather than reported to Chronicle.
  """

  @doc """
  Handles an event dispatched by Chronicle.

  Required unless the reactor only has batch functions. Called once per event for each
  partition. Must return `:ok`, `{:error, reason}`,
  or `{:ok, event_or_events}` to append a side effect (see moduledoc).
  """
  @callback handle(event :: struct(), context :: map()) ::
              :ok | {:error, term()} | {:ok, struct() | [struct()]}

  @doc "Called when a full replay of this reactor begins."
  @callback on_replay_begin() :: any()

  @doc "Called when a full replay of this reactor ends."
  @callback on_replay_end() :: any()

  @doc "Called when replay of a single partition (event source) begins."
  @callback on_partition_replay_begin(partition :: String.t()) :: any()

  @doc "Called when replay of a single partition (event source) ends."
  @callback on_partition_replay_end(partition :: String.t()) :: any()

  @doc """
  Optional. Handles an event while the reactor is being replayed, instead of `handle/2`.

  Same contract and return values as `handle/2`.
  """
  @callback handle_replay(event :: struct(), context :: map()) ::
              :ok | {:error, term()} | {:ok, struct() | [struct()]}

  @optional_callbacks handle: 2,
                      handle_replay: 2,
                      on_replay_begin: 0,
                      on_replay_end: 0,
                      on_partition_replay_begin: 1,
                      on_partition_replay_end: 1

  defmacro __using__(opts) do
    quote bind_quoted: [opts: opts] do
      @behaviour Cratis.Chronicle.Reactors.Reactor

      Module.register_attribute(__MODULE__, :chronicle_per_event, accumulate: true)
      @chronicle_observer_kind :reactor
      Module.register_attribute(__MODULE__, :observes, accumulate: true)
      Module.register_attribute(__MODULE__, :chronicle_batch_functions, accumulate: true)
      @on_definition Cratis.Chronicle.Observers.BatchFunctions

      @chronicle_reactor_batch_size Keyword.get(opts, :batch_size, [])
      @chronicle_reactor_id Keyword.get_lazy(opts, :id, fn ->
                              Cratis.Chronicle.Ids.derive(__MODULE__, :reactor)
                            end)
      @chronicle_reactor_id_source if Keyword.has_key?(opts, :id),
                                     do: :explicit,
                                     else: :derived
      @chronicle_reactor_once_only Keyword.get(opts, :once_only, false)
      @chronicle_reactor_start_at_tail Keyword.get(opts, :start_at_tail, false) == true
      @chronicle_reactor_middleware Keyword.get(opts, :middleware, [])
      @chronicle_reactor_generation_delivery Keyword.get(opts, :generation_delivery)
      @chronicle_reactor_runs_in_branch Cratis.Chronicle.Reactors.Reactor.__runs_in_branch__(
                                          Keyword.get(opts, :runs_in_branch, [])
                                        )

      @before_compile Cratis.Chronicle.Reactors.Reactor
    end
  end

  defmacro __before_compile__(env) do
    Cratis.Chronicle.Observers.BatchFunctions.reject_handles!(env)

    quote do
      @doc false
      def __chronicle_reactor__(:id), do: @chronicle_reactor_id
      def __chronicle_reactor__(:id_source), do: @chronicle_reactor_id_source

      def __chronicle_reactor__(:handles) do
        observed =
          Enum.flat_map(__chronicle_reactor__(:batch_functions), fn {_, _, _, types} -> types end)

        Enum.uniq(observed ++ __chronicle_reactor__(:per_event))
      end

      def __chronicle_reactor__(:per_event),
        do: Cratis.Chronicle.Observers.BatchFunctions.per_event(@chronicle_per_event)

      def __chronicle_reactor__(:batch_functions),
        do:
          Cratis.Chronicle.Observers.BatchFunctions.merge(
            Enum.reverse(@chronicle_batch_functions)
          )

      def __chronicle_reactor__(:batch_size), do: @chronicle_reactor_batch_size
      def __chronicle_reactor__(:once_only), do: @chronicle_reactor_once_only
      def __chronicle_reactor__(:start_at_tail), do: @chronicle_reactor_start_at_tail
      def __chronicle_reactor__(:middleware), do: @chronicle_reactor_middleware

      def __chronicle_reactor__(:generation_delivery),
        do: @chronicle_reactor_generation_delivery

      def __chronicle_reactor__(:runs_in_branch), do: @chronicle_reactor_runs_in_branch
    end
  end

  @doc false
  # Normalizes `:runs_in_branch` to a list of names, refusing a blank or non-string name when the
  # reactor compiles rather than letting it silently never match a branch.
  @spec __runs_in_branch__(String.t() | [String.t()]) :: [String.t()]
  def __runs_in_branch__(names) do
    names
    |> List.wrap()
    |> Enum.map(fn
      name when is_binary(name) and name != "" ->
        name

      name ->
        raise ArgumentError,
              "runs_in_branch takes branch names as non-empty strings; got #{inspect(name)}"
    end)
    |> Enum.uniq()
  end
end
