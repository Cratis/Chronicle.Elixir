---
sharedTopicBridge: true
---

# Reducers

Reducers are shared Chronicle read-model behavior. Use the shared reducer docs for the model, lifecycle, filtering, and client-tabbed examples.

- [Reducers](/chronicle/reducers/)
- [Getting started with reducers](/chronicle/reducers/getting-started/)
- [Reducer event processing](/chronicle/reducers/event-processing/)
- [Elixir client setup](./get-started.md)

## Handled events and the initial model

A reducer handles the events its `reduce/3` clauses match. A clause that matches `%Event{}`
handles that event; a clause that matches `%type{}` with the guard `when type in [EventA, EventB]`
handles those events. A bare catch-all clause (`_event`) handles nothing of its own.

The first event of an event source is reduced into `nil`. Define the optional `initial/1` to start
from a model instead; it receives the event context:

```elixir
defmodule MyApp.Reducers.AccountReducer do
  use Cratis.Chronicle.Reducers.Reducer, model: MyApp.ReadModels.Account

  @impl true
  def initial(context), do: %MyApp.ReadModels.Account{id: context.event_source_id, balance: 0}

  @impl true
  def reduce(%MyApp.Events.MoneyDeposited{amount: amount}, account, _context),
    do: %{account | balance: account.balance + amount}

  def reduce(%type{} = event, account, _context)
      when type in [MyApp.Events.MoneyWithdrawn, MyApp.Events.FeeCharged],
      do: %{account | balance: account.balance - event.amount}
end
```

## Reducing in batches

Chronicle delivers a page of read models (event sources) at a time, on every path. A reducer with
`reduce/3` keeps working unchanged: it folds each event source's events in order. The event
sources of a page are reduced at the same time, up to the number of schedulers online; set
`batch_size: [max_concurrency: n]` to change it, and `1` to reduce them one after another.

A reducer can instead fold with one **batch function**, declared with one `@observes` attribute
per event type. It is called once per event source, with that event source's events as a
`Cratis.Chronicle.Observers.EventBatch`, its stored read model (`nil` when there is none) and a
`Cratis.Chronicle.Observers.BatchContext`, and returns the next read model:

```elixir
defmodule MyApp.Reducers.Accounts do
  use Cratis.Chronicle.Reducers.Reducer, model: MyApp.ReadModels.Account

  @observes MyApp.Events.AccountOpened
  @observes MyApp.Events.MoneyDeposited
  @observes MyApp.Events.MoneyWithdrawn
  def fold(events, current, _context) do
    Enum.reduce(events, current, fn
      {%MyApp.Events.AccountOpened{}, ctx}, _ -> %MyApp.ReadModels.Account{id: ctx.event_source_id, balance: 0}
      {%MyApp.Events.MoneyDeposited{amount: amount}, _}, account -> %{account | balance: account.balance + amount}
      {%MyApp.Events.MoneyWithdrawn{amount: amount}, _}, account -> %{account | balance: account.balance - amount}
    end)
  end
end
```

A batch function returns the next read model, `nil` to remove it, `{:defer, retry_after_ms}` to
have the event source delivered again after the delay, or `{:error, reason}` (or raises) to fail
it. A failed or deferred event source writes no state. A reducer either has `reduce/3` clauses or
one batch function, never both, and the reducer refuses to start otherwise. A
Chronicle server before 19.122 cannot defer: the event source fails with
`Cratis.Chronicle.Observers.DeferralNotSupportedByKernel` instead.

## Passive reducers

`use Cratis.Chronicle.Reducers.Reducer` accepts an `:active` option, defaulting to `true`. Set it
to `false` for a **passive** reducer: Chronicle does not observe it, so its stored read model is not
kept up to date as events are appended. `Cratis.Chronicle.ReadModels.get_instance_by_id/3` (and
`get/3`) does not reduce on demand by key; it returns the stored instance, which stays empty for a
passive reducer. To get a current value, fold it client-side from the event log with
`Cratis.Chronicle.ReadModels.DecisionReads.get/2` inside a unit of work, or
`Cratis.Chronicle.ReadModels.DecisionReads.get_detached/2` outside one. Use a passive reducer for a
read model that backs a command-side decision and is read rarely, where continuous observation would
be wasted work. Mirrors C#'s `ReducerAttribute.IsActive`.

```elixir
defmodule MyApp.Reducers.AccountReducer do
  use Cratis.Chronicle.Reducers.Reducer, model: MyApp.ReadModels.AccountInfo, active: false

  alias MyApp.Events.OrderPlaced

  @impl true
  def reduce(%OrderPlaced{}, model, _context), do: model
end
```

## Pinning the id

`use Cratis.Chronicle.Reducers.Reducer` derives the reducer's id from its full module path:
`MyApp.Reducers.AccountReducer` becomes `"my-app-reducers-account-reducer"`. Renaming or moving the
module then changes that id, and Chronicle treats it as a *different* reducer: its read model
observation position resets. Pin the id explicitly so the module can be renamed or moved freely:

```elixir
use Cratis.Chronicle.Reducers.Reducer, id: "account-reducer", model: MyApp.ReadModels.AccountInfo
```

`mix chronicle.ids --otp-app my_app` lists each reducer's id and whether it is pinned. See
[Discovery and artifact identity drift](./discovery.md).

## Replay lifecycle hooks

Reducers support the same optional `on_replay_begin/0`, `on_replay_end/0`,
`on_partition_replay_begin/1`, and `on_partition_replay_end/1` callbacks as reactors — see
[Replay lifecycle hooks](./reactors.md#replay-lifecycle-hooks) for details. They run outside
normal `reduce/3` dispatch and are not events to reduce.

## Pinned generation delivery

By default (`:compatibility`), Chronicle upgrades every event to the handled module's own
generation before delivery, so `reduce/3` always sees that generation's shape regardless of which
generation was actually appended. That is the right default when the reducer is written against
the current generation.

Set `generation_delivery: :pinned` when the reducer is written against an **older** generation and
must see events exactly as that generation was appended, instead of upgraded to the current one:

```elixir
use Cratis.Chronicle.Reducers.Reducer, model: MyApp.ReadModels.AccountInfo, generation_delivery: :pinned
```

`context.appended_generation` then tells you which generation was actually appended (`0` means
unknown — an older kernel, or an event appended outside a registered event source).

A client-wide default applies to every reducer that doesn't set its own `:generation_delivery`:

```elixir
{Cratis.Chronicle.Client,
  ...
  event_generation_delivery: :pinned}
```

A reducer's own option always wins over the client default. With `:pinned`, a reducer handling two
generations of the same event type id has no single generation to pin to and raises
`Cratis.Chronicle.Observers.MultipleGenerationsOfEventTypeInObserver` on start.
