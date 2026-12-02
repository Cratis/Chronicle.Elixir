# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.ReadModels.ReadModel do
  @moduledoc """
  Defines a Chronicle read model: its fields, and optionally how events project into it.

  The fields are declared with `schema` (see `Cratis.Chronicle.Schema`). A read model built by a
  reducer or a declarative projection stops there. A **model-bound** read model also implements
  `define/1`, a pipeline over a `Cratis.Chronicle.Projections.Definition`:

      defmodule MyApp.ReadModels.Account do
        use Cratis.Chronicle.ReadModels.ReadModel

        schema do
          field :account_id, :string
          field :owner_name, :string
          field :balance, :integer
          field :transaction_count, :integer
        end

        @impl true
        def define(projection) do
          projection
          |> from(MyApp.Events.AccountOpened,
            set: [account_id: :event_source_id, owner_name: :owner_name, balance: :initial_balance]
          )
          |> from(MyApp.Events.FundsDeposited, add: [balance: :amount, transaction_count: 1])
          |> from(MyApp.Events.FundsWithdrawn,
            subtract: [balance: :amount],
            add: [transaction_count: 1]
          )
        end
      end

  ## Options of `use Cratis.Chronicle.ReadModels.ReadModel`

    * `:id` — the read model's identifier, also the name of its container in the sink. Derived from
      the last module segment when omitted (`MyApp.ReadModels.Account` becomes `"account"`); see
      `Cratis.Chronicle.Ids`. Pin it when you rename the module.
    * `:passive` — the projection does not observe events nor write to a sink; instances are
      projected on demand when looked up by key. Defaults to `false`.
    * `:not_rewindable` — the projection cannot be replayed.
    * `:event_sequence` — the event sequence the projection observes. Defaults to `"event-log"`.

  ## Mappings

  ### `from/3`

  Maps properties from an event onto the read model.

      |> from(MyApp.Events.AccountOpened,
        set: [account_id: :event_source_id, owner_name: :owner_name],
        count: :transaction_count
      )

  Options:
    * `:key` — key expression identifying the model instance.
      Defaults to `"$eventSourceId"` when omitted. Use `{:composite, parts}` for an
      ordered list of key-part mappings, and `{:event_context, "Occurred.Week"}`
      to map a key part to an event-context property path.
    * `:parent_key` — parent key for nested models
    * `:set` — keyword list of `field: expression` pairs to set directly
    * `:set_once` — like `:set`, but only while the field (or dictionary entry) has no value yet
    * `:add` — keyword list of `field: expression` pairs to add to
    * `:subtract` — keyword list of `field: expression` pairs to subtract from
    * `:count` — field atom (or list) to increment by 1 on each event occurrence
    * `:remove` — keyword list of `dictionary: key_source` pairs; removes that dictionary entry
    * `:clear` — fields set back to no value

  ### Dictionary entries

  A map field can be keyed by a value from the event. A key source is
  `{:event_content, :property}` (an atom is sent camelCase; a string such as `"customer.id"`
  is used as written), `{:event_context, :property}` or
  `{:caused_by, :subject | :name | :user_name}`.

      |> from(MyApp.Events.PriceSet,
        set: [prices: {:entry, {:event_content, :sku}, :price}],
        set_once: [first_prices: {:entry, {:event_content, :sku}, :price}]
      )
      |> from(MyApp.Events.PriceWithdrawn, remove: [prices: {:event_content, :sku}])
      |> from(MyApp.Events.ItemSold,
        add: [sold: {:entry, {:event_content, :sku}, :quantity}],
        count: [sales: {:event_content, :sku}],
        increment: [sales_by_user: {:caused_by, :user_name}]
      )

  `:set`, `:set_once`, `:add` and `:subtract` take `{:entry, key_source, expression}`;
  `:count`, `:increment`, `:decrement` and `:remove` take the key source itself.

  ### `join/3`

  Joins a secondary event onto the model by a matching field.

      |> join(MyApp.Events.AccountVerified, on: "accountId", set: [verified: true])

  Options:
    * `:on` — **(required)** the field name in the event to join on
    * `:key` — key expression (defaults to `"$eventSourceId"`)
    * `:set`, `:add`, `:subtract` — property mappings

  ### `removed_with/3`

  Removes the model instance when the given event occurs.

      |> removed_with(MyApp.Events.AccountClosed)

  Options:
    * `:key` — key expression (defaults to `"$eventSourceId"`)
    * `:parent_key` — parent key for nested models

  ### `removed_with_join/3`

  Removes the model instance when a secondary event — from a different event source — matches it
  by a property instead of by the model's own key. Mirrors the .NET client's
  `RemovedWithJoin<TEvent>` attribute.

      |> removed_with_join(MyApp.Events.AccountFlaggedForClosure, key: :account_id)

  Options:
    * `:key` — the property on the event that identifies the instance to remove.
      Defaults to `"$eventSourceId"`.

  ### `clear_with/4`

  Sets fields back to no value when the given event occurs — sugar for
  `from(event, clear: [...])`.

      |> clear_with(MyApp.Events.DiscountRemoved, [:discount_code])

  ### `from_every/2`

  Applies property mappings on every event, regardless of type.

      |> from_every(set: [last_activity: "Occurred"])

  For dictionary properties keyed by event context values:

      |> from_every(increment: [event_counts: {:event_context, :type}])

  This increments a map field `event_counts` with keys derived from the event type
  identifier, producing one counter per distinct event type.

  Options:
    * `:set`, `:add`, `:subtract` — property mappings applied to every event
    * `:count` — field atom to increment by 1 on each event occurrence
    * `:increment`, `:decrement` — keyword lists; use `field: {:event_context, :property}` for
      dictionary fields keyed by event context values

  ### `no_auto_map/2`

  Chronicle maps event properties onto read model properties of the same name. `no_auto_map()`
  turns that off for the whole projection; `no_auto_map([:balance])` excludes just those fields.

  ### `children/4`, `variant_of/3`, `enters_on/3`

  Child collections, mutually exclusive variants of one entity and the events that enter a
  variant. See `Cratis.Chronicle.Projections.Definition`.

  ## Composite Keys

  Key parts use the same event-field atoms, explicit expression strings, and
  literals as other keys. Target names are preserved and parts are emitted in
  list order. A composite key requires a non-empty list of `{name, part}` pairs
  with string or atom names; nested composite keys are not supported.
  Event-context paths must be strings containing only letters, dots and
  parentheses, matching the kernel's accepted characters. Invalid keys raise
  `ArgumentError` identifying the read model and offending part.
  Paths are passed to the kernel unchanged, without adding method parentheses:

      |> from(MyApp.Events.AccountOpened,
        key:
          {:composite,
           [
             {"Year", {:event_context, "Occurred.Year"}},
             {"Week", {:event_context, "Occurred.Week"}}
           ]},
        count: :transaction_count
      )

  This emits
  `$composite(Year=$eventContext(Occurred.Year),Week=$eventContext(Occurred.Week))`,
  matching the .NET client. The kernel evaluates the date parts; the client does
  not calculate them. `Occurred.Week` is the ISO 8601 week number (1–53): weeks
  start on Monday and week 1 contains the first Thursday.

  `Occurred.Year` is the calendar year, not the ISO week-based year. Pairing it
  with `Occurred.Week` can split a week around New Year. A week-based-year
  accessor is tracked in https://github.com/Cratis/Chronicle/issues/4505.

  These key options also work in `Cratis.Chronicle.Projections.Projection` declarations.

  ## Property Expressions

  Values in `set:`, `add:`, and `subtract:` lists can be atoms, strings, or
  literals:

  - Use atoms for event fields (preferred): `:owner_name`, `:amount`
  - Use `:event_source_id` and `:occurred` for built-in context values
  - Use strings for advanced Chronicle expressions when needed
  - Use numbers and booleans as literal values

  | Expression | Meaning |
  |-----------|---------|
  | `:owner_name` | The `owner_name` field from the event |
  | `:event_source_id` | The event source identifier |
  | `:occurred` | When the event was recorded |
  | `{:caused_by, :subject \\| :name \\| :user_name}` | A property of the identity that caused the event |
  | `{:event_context, :sequence_number}` | A property of the event context: an atom is PascalCase, a string is the path (`"EventType.Id"`) |
  | `1`, `true` | A literal number or boolean |
  | `{:value, "Renamed"}` | A constant of any type: a string, an enum member (`{:value, :draft}`), a date or time, a number, a boolean; `{:value, nil}` clears |
  | `"$add(amount, balance)"` | An explicit Chronicle expression |

  A plain string is an expression, never a constant: `set: [title: "Renamed"]` reads the event
  property `Renamed`. Use `{:value, "Renamed"}` for the text. The kernel accepts letters, digits,
  spaces and `. _ / : * + -` in a constant. A value is converted to the type of the field it is
  set on, so `{:value, :draft}` into an enum and an ISO 8601 event string into a `:datetime` both
  work.

  ## Registering with Cratis.Chronicle.Client

      {Cratis.Chronicle.Client,
        ...
        read_models: [MyApp.ReadModels.Account]}

  ## Passive Read Models

  Pass `passive: true` to mark a read model as passive. A passive projection does not
  actively observe events and never writes to a materialized sink — its instances are
  resolved on demand via immediate projection when looked up by id. This is useful for
  read models that only need to be queried by key (for example, from within a reactor).

      defmodule MyApp.ReadModels.Application do
        use Cratis.Chronicle.ReadModels.ReadModel, passive: true

        schema do
          field :id, :string
          field :name, :string
        end

        @impl true
        def define(projection) do
          projection |> from(MyApp.Events.ApplicationCreated, set: [id: :event_source_id])
        end
      end
  """

  alias Cratis.Chronicle.Projections.Definition

  @doc """
  How events project into this read model. Optional: a read model without it is built by a
  reducer or a declarative projection.
  """
  @callback define(Definition.t()) :: Definition.t()

  @optional_callbacks define: 1

  @doc false
  defmacro __using__(opts) do
    if Keyword.has_key?(opts, :types) do
      raise CompileError,
        file: __CALLER__.file,
        line: __CALLER__.line,
        description:
          "#{inspect(__CALLER__.module)}: the types: option was removed in Chronicle 5.0. " <>
            "Declare the fields with their types in schema do ... end; see Cratis.Chronicle.Schema"
    end

    quote bind_quoted: [opts: opts] do
      @behaviour Cratis.Chronicle.ReadModels.ReadModel

      Module.register_attribute(__MODULE__, :chronicle_pii, accumulate: true)
      Module.register_attribute(__MODULE__, :chronicle_encrypted, accumulate: true)
      Module.register_attribute(__MODULE__, :chronicle_subject, [])

      @chronicle_read_model_id_source if Keyword.has_key?(opts, :id),
                                        do: :explicit,
                                        else: :derived
      @chronicle_read_model_id Keyword.get_lazy(opts, :id, fn ->
                                 Cratis.Chronicle.Ids.derive(__MODULE__, :read_model)
                               end)
      @chronicle_read_model_passive Keyword.get(opts, :passive, false)
      @chronicle_read_model_rewindable not Keyword.get(opts, :not_rewindable, false)
      @chronicle_read_model_event_sequence Keyword.get(opts, :event_sequence, "event-log")

      import Cratis.Chronicle.Projections.Definition,
        except: [new: 1, of: 2, check!: 2]

      import Cratis.Chronicle.Compliance, only: [subject: 1]
      import Cratis.Chronicle.Schema, only: [schema: 1]

      @before_compile Cratis.Chronicle.ReadModels.ReadModel
      @after_compile Cratis.Chronicle.ReadModels.ReadModel
    end
  end

  @doc """
  Resolves `no_auto_map` declarations, in declaration order, into the AutoMap setting and the
  excluded fields.

  Returns `{:disabled, []}` when AutoMap is off for the whole projection, `{:enabled, fields}`
  when specific fields are excluded, and `{:inherit, []}` when nothing was declared - which
  leaves the kernel's own default in place.
  """
  @spec resolve_no_auto_map([:all | [atom()]]) :: {:inherit | :enabled | :disabled, [atom()]}
  def resolve_no_auto_map([]), do: {:inherit, []}

  def resolve_no_auto_map(declarations) do
    if Enum.member?(declarations, :all) do
      {:disabled, []}
    else
      {:enabled, declarations |> List.flatten() |> Enum.uniq()}
    end
  end

  @doc false
  def __after_compile__(env, _bytecode), do: Definition.check!(env, env.module)

  defmacro __before_compile__(env) do
    Cratis.Chronicle.Schema.require_schema!(env, "a read model")

    quote do
      @doc false
      def __chronicle_read_model__(:id), do: @chronicle_read_model_id
      def __chronicle_read_model__(:id_source), do: @chronicle_read_model_id_source
      def __chronicle_read_model__(:passive?), do: @chronicle_read_model_passive
      def __chronicle_read_model__(:rewindable?), do: @chronicle_read_model_rewindable
      def __chronicle_read_model__(:event_sequence), do: @chronicle_read_model_event_sequence
      def __chronicle_read_model__(:pii), do: Enum.reverse(@chronicle_pii)
      def __chronicle_read_model__(:encrypted), do: Enum.reverse(@chronicle_encrypted)
      def __chronicle_read_model__(:subject), do: @chronicle_subject

      def __chronicle_read_model__(:has_projection?),
        do:
          Cratis.Chronicle.Projections.Definition.mappings?(__chronicle_read_model__(:definition))

      def __chronicle_read_model__(:definition),
        do: Cratis.Chronicle.Projections.Definition.of(__MODULE__, __MODULE__)

      def __chronicle_read_model__(:no_auto_map),
        do:
          Cratis.Chronicle.ReadModels.ReadModel.resolve_no_auto_map(
            __chronicle_read_model__(:definition).no_auto_map
          )

      def __chronicle_read_model__(key)
          when key in [
                 :from,
                 :join,
                 :removed_with,
                 :removed_with_join,
                 :children,
                 :from_every,
                 :variant_identity,
                 :variant_key,
                 :enters_on
               ],
          do: Map.fetch!(__chronicle_read_model__(:definition), key)

      @doc false
      def __chronicle_pii__, do: Enum.reverse(@chronicle_pii)

      @doc false
      def __chronicle_encrypted__, do: Enum.reverse(@chronicle_encrypted)
    end
  end
end
