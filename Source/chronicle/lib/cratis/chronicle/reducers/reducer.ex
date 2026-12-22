# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Reducers.Reducer do
  @moduledoc """
  Behaviour and macro for defining Chronicle reducers.

  Reducers build and maintain read models by folding events into state.
  Each event type that the reducer handles is applied in order, progressively
  updating the read model from its initial state.

  ## Defining a reducer

  Use `Cratis.Chronicle.Reducers.Reducer` in a module and implement the `reduce/3` callback with
  one clause per event type. The event types the reducer folds are read from the `%Event{}`
  pattern of each clause's first argument, or from a `%type{}` pattern guarded by
  `type in [EventA, EventB]`; a catch-all clause (`_event`) folds nothing of its own. `initial/1`, when defined, is the model the first event of
  an event source is reduced into, instead of `nil`.

      defmodule MyApp.Reducers.AccountReducer do
        use Cratis.Chronicle.Reducers.Reducer, model: MyApp.ReadModels.Account

        @impl true
        def initial(context), do: %MyApp.ReadModels.Account{account_id: context.event_source_id}

        @impl true
        def reduce(%MyApp.Events.AccountOpened{} = event, model, _context) do
          %{model | owner_name: event.owner_name, balance: event.initial_balance}
        end

        def reduce(%MyApp.Events.FundsDeposited{} = event, model, _context) do
          %{model | balance: model.balance + event.amount}
        end

        def reduce(%MyApp.Events.FundsWithdrawn{} = event, model, _context) do
          %{model | balance: model.balance - event.amount}
        end
      end

  ## Options for `use Cratis.Chronicle.Reducers.Reducer`

    * `:model` — **(required)** the read model module this reducer produces.
    * `:id` — a stable string identifier. Derived from the full module name when omitted
      (`MyApp.Reducers.Account` becomes `"my-app-reducers-account"`); see `Cratis.Chronicle.Ids`.
      The id keys the reducer's position, so pin it when you rename or move the module.
    * `:active` — whether Chronicle actively keeps this reducer's read model up
      to date as events are appended. Defaults to `true`. Set to `false` for a
      **passive** reducer: Chronicle does not observe it, so its stored read model is
      not kept up to date. `Cratis.Chronicle.ReadModels.get/3` does not reduce on demand
      by key; it returns the stored instance, which stays empty for a passive reducer.
      To get a current value, fold it client-side from the event log with
      `Cratis.Chronicle.ReadModels.DecisionReads.get/2` (inside a unit of work) or
      `Cratis.Chronicle.ReadModels.DecisionReads.get_detached/2`. Use it for a reducer
      whose only purpose is a command-side decision, where continuous observation
      would be wasted work.
    * `:generation_delivery` — `:compatibility` (default) or `:pinned`. See
      "Pinned generation delivery" below.
    * `:batch_size` — `:max_concurrency` is how many read models (event sources) of one page are
      reduced at the same time (default: the number of schedulers online); `:max_events`,
      `:max_bytes` and `:max_delay_milliseconds` bound the pages Chronicle delivers.

  ## Batch functions

  Instead of `reduce/3`, a reducer can fold with one batch function, declared
  with one `@observes` attribute per event type. It is called once per event source in a page,
  with that event source's events as a `Cratis.Chronicle.Observers.EventBatch` of `{event, context}`
  tuples, its stored read model (or `nil`) and a `Cratis.Chronicle.Observers.BatchContext`:

      @observes MyApp.Events.AccountOpened
      @observes MyApp.Events.FundsDeposited
      def fold(events, current, _context) do
        Enum.reduce(events, current, fn
          {%MyApp.Events.AccountOpened{} = opened, _ctx}, _ -> %MyApp.ReadModels.Account{balance: opened.initial_balance}
          {%MyApp.Events.FundsDeposited{amount: amount}, _ctx}, account -> %{account | balance: account.balance + amount}
        end)
      end

  It returns the next read model, `nil` to remove it, `{:defer, retry_after_ms}` to have the
  event source delivered again after the delay, or `{:error, reason}` (or raises) to fail it. A
  reducer has either `reduce/3` clauses or one batch function, never both; it refuses to
  start otherwise.

  ## Pinned generation delivery

  By default (`:compatibility`), Chronicle upgrades every event to the handled module's own
  generation before delivery, so `reduce/3` always sees that generation's shape regardless of
  which generation was actually appended. Set `generation_delivery: :pinned` to receive each
  event exactly as its own generation was appended instead - useful when a reducer is written
  against an older generation and must see its original content rather than the upgraded one.
  `context.appended_generation` then tells you which generation was actually appended (`0`
  means unknown - an older kernel, or an event appended outside a registered event source).

  A client-wide default applies to every reducer that doesn't set `:generation_delivery`
  itself: pass `event_generation_delivery: :pinned` to `Cratis.Chronicle.Client`. A reducer's own
  `:generation_delivery` option always wins over the client default.

  With `:pinned`, a reducer that handles two generations of the same event type id has no
  single generation to pin to and raises
  `Cratis.Chronicle.Observers.MultipleGenerationsOfEventTypeInObserver` on start.

  ## Registering with Cratis.Chronicle.Client

      {Cratis.Chronicle.Client,
        ...
        reducers: [MyApp.Reducers.AccountReducer]}

  ## How reducers work

  When Chronicle needs the current state of a read model, it:

  1. Fetches the stored read model JSON (or starts with `nil`)
  2. Fetches all new events for the relevant event source
  3. Sends them to the reducer as a `ReduceOperationMessage`
  4. The reducer applies each event via `reduce/3` and returns the final state

  The model is stored by Chronicle between calls, so `reduce/3` only receives
  events that occurred since the last successful reduction.

  ## Event context

  The third argument to `reduce/3` is a `Cratis.Chronicle.Events.EventContext` struct (a map, so
  pattern matches on keys such as `:event_source_id` keep working). Besides the position
  (`:sequence_number`, `:event_source_id`, `:occurred`) it carries `:caused_by` - the identity
  that caused the event - the `:causation` chain, `:correlation_id`, `:tags`, `:hash`,
  `:subject`, the event type and stream, and the `:observation_state`. A reducer can therefore
  record *who* caused a change without the author being copied into every event payload.

  ## Replay lifecycle (optional)

  Implement any of `on_replay_begin/0`, `on_replay_end/0`,
  `on_partition_replay_begin/1`, `on_partition_replay_end/1` to be notified when
  Chronicle starts or finishes replaying this reducer — either as a whole, or
  for a single partition (event source). All four are optional; implement only
  the ones you need. These are notifications, not events to reduce — they run
  outside the normal `reduce/3` dispatch, and a raised exception is logged and
  swallowed rather than reported to Chronicle.
  """

  @doc """
  Applies an event to the current read model state.

  Required unless the reducer folds with a batch function.

  Receives the event struct, the current model (or `nil` on first event), and
  a context map. Returns the updated read model struct.
  """
  @callback reduce(event :: struct(), model :: struct() | nil, context :: map()) :: struct()

  @doc """
  The read model `reduce/3` starts from for an event source that has none yet.

  Optional. Without it `reduce/3` receives `nil` for the first event of an event source.
  Receives the context of that first event.
  """
  @callback initial(context :: map()) :: struct()

  @doc "Called when a full replay of this reducer begins."
  @callback on_replay_begin() :: any()

  @doc "Called when a full replay of this reducer ends."
  @callback on_replay_end() :: any()

  @doc "Called when replay of a single partition (event source) begins."
  @callback on_partition_replay_begin(partition :: String.t()) :: any()

  @doc "Called when replay of a single partition (event source) ends."
  @callback on_partition_replay_end(partition :: String.t()) :: any()

  @optional_callbacks reduce: 3,
                      initial: 1,
                      on_replay_begin: 0,
                      on_replay_end: 0,
                      on_partition_replay_begin: 1,
                      on_partition_replay_end: 1

  @doc """
  Applies one event to `model` with `module`'s `reduce/3`, starting from `initial/1` when the
  event source has no read model yet and the reducer defines it.
  """
  @spec apply_event(module(), struct(), struct() | nil, map()) :: struct() | nil
  def apply_event(module, event, nil, context) do
    model = if function_exported?(module, :initial, 1), do: module.initial(context), else: nil
    module.reduce(event, model, context)
  end

  def apply_event(module, event, model, context), do: module.reduce(event, model, context)

  defmacro __using__(opts) do
    model = Keyword.fetch!(opts, :model)

    quote bind_quoted: [opts: opts, model: model] do
      @behaviour Cratis.Chronicle.Reducers.Reducer

      Module.register_attribute(__MODULE__, :chronicle_per_event, accumulate: true)
      @chronicle_observer_kind :reducer
      Module.register_attribute(__MODULE__, :observes, accumulate: true)
      Module.register_attribute(__MODULE__, :chronicle_batch_functions, accumulate: true)
      @on_definition Cratis.Chronicle.Observers.BatchFunctions

      @chronicle_reducer_batch_size Keyword.get(opts, :batch_size, [])
      @chronicle_reducer_model model
      @chronicle_reducer_id Keyword.get_lazy(opts, :id, fn ->
                              Cratis.Chronicle.Ids.derive(__MODULE__, :reducer)
                            end)
      @chronicle_reducer_id_source if Keyword.has_key?(opts, :id),
                                     do: :explicit,
                                     else: :derived
      @chronicle_reducer_active Keyword.get(opts, :active, true)
      @chronicle_reducer_middleware Keyword.get(opts, :middleware, [])
      @chronicle_reducer_generation_delivery Keyword.get(opts, :generation_delivery)

      @before_compile Cratis.Chronicle.Reducers.Reducer
    end
  end

  defmacro __before_compile__(env) do
    Cratis.Chronicle.Observers.BatchFunctions.reject_handles!(env)

    quote do
      @doc false
      def __chronicle_reducer__(:id), do: @chronicle_reducer_id
      def __chronicle_reducer__(:id_source), do: @chronicle_reducer_id_source
      def __chronicle_reducer__(:model), do: @chronicle_reducer_model

      def __chronicle_reducer__(:handles) do
        observed =
          Enum.flat_map(__chronicle_reducer__(:batch_functions), fn {_, _, _, types} -> types end)

        Enum.uniq(observed ++ __chronicle_reducer__(:per_event))
      end

      def __chronicle_reducer__(:per_event),
        do: Cratis.Chronicle.Observers.BatchFunctions.per_event(@chronicle_per_event)

      def __chronicle_reducer__(:batch_functions),
        do:
          Cratis.Chronicle.Observers.BatchFunctions.merge(
            Enum.reverse(@chronicle_batch_functions)
          )

      def __chronicle_reducer__(:batch_size), do: @chronicle_reducer_batch_size
      def __chronicle_reducer__(:active), do: @chronicle_reducer_active
      def __chronicle_reducer__(:middleware), do: @chronicle_reducer_middleware

      def __chronicle_reducer__(:generation_delivery),
        do: @chronicle_reducer_generation_delivery
    end
  end
end
