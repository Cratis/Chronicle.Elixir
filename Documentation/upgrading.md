---
title: Upgrading
description: Upgrade the Chronicle Elixir client to 5.0 with mix chronicle.upgrade, move to derived ids when you choose to, and rename module references for 4.0.
---

## Upgrading to 5.0

Version 5.0 changes how artifacts are declared. Event types and read models declare their fields in a `schema` block, the events a reactor or reducer handles come from its function clauses, projections are values built by `define/1`, and an artifact without `id:` gets a derived kebab-case id. `mix chronicle.upgrade` rewrites supported declarations and leaves reactors and reducers for manual review.

### Steps

1. Bump the dependency in `mix.exs`:

   ```elixir
   {:cratis_chronicle, "~> 5.0"}
   ```

2. Fetch it:

   ```shell
   mix deps.get
   ```

3. Rewrite your code:

   ```shell
   mix chronicle.upgrade
   ```

   The task rewrites `lib` and `test`, or the paths you pass (`mix chronicle.upgrade lib/my_app/events`). `--dry-run` lists the files it would change and its notices without writing. It does not compile your application. On files it rewrites, it also applies the 4.0 rename below, so it can upgrade a 3.x application too.

4. Add the client to `import_deps` in `.formatter.exs`, so `field` and the other declarations format without parentheses:

   ```elixir
   [
     import_deps: [:cratis_chronicle],
     inputs: ["{mix,.formatter}.exs", "{config,lib,test}/**/*.{ex,exs}"]
   ]
   ```

5. Act on the notices the task printed. A notice names the file and what to review, such as a field whose type the task could not read from its default. Files that may contain a reactor or reducer are left byte-for-byte unchanged, including the 4.0 name prefixes and formatting. The notice gives each module name and lists its declared `@handles` and `@observes` values separately, as written. A file that cannot be classified statically, for example because a macro generates declarations, is also left unchanged. Review the 5.0 inferred subscription by hand before deploying. The task exits with `1` while there are notices.

6. Compile:

   ```shell
   mix compile
   ```

7. Review the result with `git diff`.

### What changed

**Event types and read models declare their fields in a `schema` block.** `defstruct`, the `types:` option and the `pii` and `encrypted` field macros are gone. A field's type and its compliance marking sit on the field. `pii: true` or `pii: "details"` marks personal data; `encrypted: true`, a scope (`:subject`, `:namespace`, `:global`) or `{scope, "details"}` encrypts a field that is not personal data. A field marked both fails compilation. The types and their defaults are listed in `Cratis.Chronicle.Schema`. A value object nested in an event or read model can `use Cratis.Chronicle.Schema` and declare its fields the same way. `unique`, `unique_event_type`, `remove_constraint`, `closes_stream` and `subject` are unchanged.

```elixir
# 4.x
defmodule MyApp.Events.AccountOpened do
  use Cratis.Chronicle.Events.EventType, id: "account-opened"
  defstruct owner: "", balance: 0

  pii :owner, "Account holder"
end

# 5.0
defmodule MyApp.Events.AccountOpened do
  use Cratis.Chronicle.Events.EventType

  schema do
    field :owner, :string, pii: "Account holder"
    field :balance, :integer
  end
end
```

`id: "account-opened"` is what 5.0 derives for `AccountOpened`, so the task removed it.

**The events a reactor or reducer handles come from its clauses.** Chronicle 5.0 no longer supports `@handles`. The task does not edit those modules; the example below shows a manual migration. Each `handle/2`, `handle_replay/2` or `reduce/3` clause that matches `%Event{}` handles that event. A clause that matches `%type{}` with the guard `when type in [EventA, EventB]` handles those events. A bare catch-all clause (`_event`) handles nothing of its own. Batch functions keep `@observes`. A reducer can define `initial/1`, the model the first event of an event source is reduced into instead of `nil`.

```elixir
# 4.x
defmodule MyApp.Reducers.AccountReducer do
  use Cratis.Chronicle.Reducers.Reducer, model: MyApp.ReadModels.Account

  @handles MyApp.Events.AccountOpened
  @handles MyApp.Events.FundsDeposited

  @impl true
  def reduce(%MyApp.Events.AccountOpened{} = event, _model, _context),
    do: %MyApp.ReadModels.Account{balance: event.balance}

  def reduce(%MyApp.Events.FundsDeposited{} = event, model, _context),
    do: %{model | balance: model.balance + event.amount}
end

# 5.0
defmodule MyApp.Reducers.AccountReducer do
  use Cratis.Chronicle.Reducers.Reducer,
    model: MyApp.ReadModels.Account,
    id: "Elixir.MyApp.Reducers.AccountReducer"

  @impl true
  def reduce(%MyApp.Events.AccountOpened{} = event, _model, _context),
    do: %MyApp.ReadModels.Account{balance: event.balance}

  def reduce(%MyApp.Events.FundsDeposited{} = event, model, _context),
    do: %{model | balance: model.balance + event.amount}
end
```

If a catch-all clause relied on `@handles`, review which events it should receive under 5.0 before deciding how to migrate it.

**Projections can be declared on the read model.** `from_event`, `removed_with_event`, `variant_of_identity` and `enters_on_event` on the type, and `set_from:`, `set_value:`, `set_from_context:`, `add_from:`, `subtract_from:`, `increment:`, `decrement:`, `count:`, `clear_with:`, `from_every:`, `join:`, `children_from:`, `removed_with:`, `no_auto_map:` and `not_projected:` on a field, are the counterpart of the .NET model-bound attributes. `define/1` adds to them. A projection mapping takes `{:value, constant}` for a constant and `{:event_context, path}` for an event context property, and the in-memory `Cratis.Chronicle.Testing.Projections` evaluates children, `from_every` and the event context.

**Projections are values.** A model-bound read model, a declarative projection and a global handler implement `define/1`, which receives an empty projection and returns it through a pipeline of `from/3`, `join/3`, `removed_with/3`, `removed_with_join/3`, `clear_with/4`, `from_every/2`, `no_auto_map/2`, `children/4` (or the one-line `children/3`), `variant_of/3` and `enters_on/3`. The projection macros are removed. The definition is still checked when the module compiles. See `Cratis.Chronicle.Projections.Definition`.

```elixir
# 4.x
defmodule MyApp.ReadModels.Account do
  use Cratis.Chronicle.ReadModels.ReadModel
  defstruct id: "", balance: 0

  from MyApp.Events.AccountOpened, set: [id: :event_source_id]
  from MyApp.Events.FundsDeposited, add: [balance: :amount]
end

# 5.0
defmodule MyApp.ReadModels.Account do
  use Cratis.Chronicle.ReadModels.ReadModel, id: "Account"

  schema do
    field :id, :string
    field :balance, :integer
  end

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.AccountOpened, set: [id: :event_source_id])
    |> from(MyApp.Events.FundsDeposited, add: [balance: :amount])
  end
end
```

**`id:` is optional everywhere, and derived ids are kebab-case.** Event types, read models and webhooks derive their id from the last module segment (`MyApp.Orders.OrderPlaced` becomes `"order-placed"`). Reactors, reducers, projections, seeders and event store subscriptions derive it from the full module path (`MyApp.Shipping.Forward` becomes `"my-app-shipping-forward"`). Set the casing at compile time with `config :cratis_chronicle, :ids, :kebab` (the default), `:snake` or `:pascal`. A read model's id is also the name of its container in the sink. The defaulted-id warning and the `warn_defaulted_ids` client option are removed; delete the option from your client configuration.

4.x derived different ids: a reactor, reducer, seeder or event store subscription was registered under `to_string(module)`, such as `"Elixir.MyApp.Reducers.AccountReducer"`, and a read model, projection or webhook under its last module segment, such as `"Account"`. Event types had no derived id. For declarations it rewrites, the task pins an id whose 5.0 default differs from the id your application registered under, and removes an explicit `id:` that equals the 5.0 default. For reactors, reducers, and other files left unchanged, check the registered ids by hand. For example, the reducer migration above pins its registered id manually.

`mix chronicle.ids --otp-app my_app` lists every event type, read model, reactor, reducer and projection with its id, whether the id is pinned, and the id 5.0 would derive.

### Moving to derived ids

The pinned ids keep working indefinitely. Move an artifact to its derived id only when you want the shorter name, and roll the move out per event store and per tenant (namespace): the kernel has no rename, so a move registers a new artifact next to the old one.

List the artifacts whose pinned id differs from the derived one:

```shell
mix chronicle.ids --otp-app my_app --movable
```

What a move takes depends on the kind of artifact.

**Event types: do not move.** The id is stored with every event. Keep it pinned.

**Read models, projections and reducers: move by rebuilding.**

1. Remove the `id:` and deploy. The kernel registers the observer under the new id and rebuilds the read model into a new container from the beginning of the log.
2. Until the new observer has caught up, queries return incomplete data. Keep traffic on the old read model or accept that.
3. Wait until the new observer is caught up:

   ```elixir
   {:ok, observer} = Cratis.Chronicle.Observers.get("my-app-reducers-account-reducer")
   observer != nil and Cratis.Chronicle.Observers.ObserverInformation.caught_up?(observer)
   ```

4. Remove the old observer:

   ```elixir
   {:ok, result} = Cratis.Chronicle.Observers.remove("Elixir.MyApp.Reducers.AccountReducer")
   Cratis.Chronicle.Observers.RemovalResult.removed?(result)
   ```

   `remove/2` refuses while the old observer is running or has a subscribed client in any namespace, so every instance of your application must be running the new code first. See `Cratis.Chronicle.Observers.remove/2`.

5. Drop the old container in your sink yourself. Neither the client nor the kernel removes it.

**Reactors: do not move.** A reactor under a new id starts from the beginning of the log and runs its side effects again. Keep it pinned.

## Upgrading to 4.0

Version 4.0 moves every module from `Chronicle` to `Cratis.Chronicle`, so the client sits in the same vendor namespace as the other Cratis packages and cannot collide with another library that defines a top-level `Chronicle` module.

### What to rename

Replace `Chronicle.` with `Cratis.Chronicle.` wherever you refer to a module of the client:

```elixir
# Before
use Chronicle.Events.EventType, id: "author-registered"
{:ok, authors} = Chronicle.all(MyApp.Authors.Author)

# After
use Cratis.Chronicle.Events.EventType, id: "author-registered"
{:ok, authors} = Cratis.Chronicle.all(MyApp.Authors.Author)
```

That covers `use`, `alias`, `import`, `@behaviour`, type specs and function calls, including the testing helpers such as `Chronicle.Testing`. A search and replace of `Chronicle.` with `Cratis.Chronicle.` on your own code is enough; the sources of the client moved from `lib/chronicle` to `lib/cratis/chronicle`.

### What stays the same

- The Hex package and OTP application: `{:cratis_chronicle, "~> 4.0"}` and `:cratis_chronicle`, including every `config :cratis_chronicle` key.
- Mix tasks (`mix chronicle.install`, `mix chronicle.discover`) and the `:chronicle` Mix compiler.
- Telemetry event names (`[:chronicle, ...]`), the OpenTelemetry scope `Cratis.Chronicle.Client`, and everything on the wire. Event type ids, observer ids and read model names are unchanged, so stored events and registered observers keep working without a migration.
- Your own modules. Defaults that derive from a module name, such as a capture or seeder id, use *your* module's name, which you did not rename.
