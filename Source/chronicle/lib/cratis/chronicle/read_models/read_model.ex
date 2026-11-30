# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.ReadModels.ReadModel do
  alias Cratis.Chronicle.Projections.Validation

  @moduledoc """
  Macro for defining Chronicle read models with embedded model-bound projections.

  Use `Cratis.Chronicle.ReadModels.ReadModel` in a struct module to define both the read model
  shape and how Chronicle should project events into it. The projection
  definition lives right next to the struct fields — no separate projection
  module is needed.

  ## Quick Example

      defmodule MyApp.ReadModels.Account do
        use Cratis.Chronicle.ReadModels.ReadModel

        defstruct account_id: nil, owner_name: nil, balance: 0, transaction_count: 0

        from MyApp.Events.AccountOpened,
          set: [
            account_id: :event_source_id,
            owner_name: :owner_name,
            balance: :initial_balance
          ]

        from MyApp.Events.FundsDeposited,
          add: [balance: :amount, transaction_count: 1]

        from MyApp.Events.FundsWithdrawn,
          subtract: [balance: :amount],
          add: [transaction_count: 1]
      end

  ## Projection Macros

  ### `from/2`

  Maps properties from an event onto the read model.

      from MyApp.Events.AccountOpened,
        set: [account_id: :event_source_id, owner_name: :owner_name],
        count: :transaction_count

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

  ### Dictionary entries

  A map field can be keyed by a value from the event. A key source is
  `{:event_content, :property}` (an atom is sent camelCase; a string such as `"customer.id"`
  is used as written), `{:event_context, :property}` or
  `{:caused_by, :subject | :name | :user_name}`.

      from MyApp.Events.PriceSet,
        set: [prices: {:entry, {:event_content, :sku}, :price}],
        set_once: [first_prices: {:entry, {:event_content, :sku}, :price}]

      from MyApp.Events.PriceWithdrawn, remove: [prices: {:event_content, :sku}]

      from MyApp.Events.ItemSold,
        add: [sold: {:entry, {:event_content, :sku}, :quantity}],
        count: [sales: {:event_content, :sku}],
        increment: [sales_by_user: {:caused_by, :user_name}]

  `:set`, `:set_once`, `:add` and `:subtract` take `{:entry, key_source, expression}`;
  `:count`, `:increment`, `:decrement` and `:remove` take the key source itself.

  ### `join/2`

  Joins a secondary event onto the model by a matching field.

      join MyApp.Events.AccountVerified,
        on: "accountId",
        set: [verified: true]

  Options:
    * `:on` — **(required)** the field name in the event to join on
    * `:key` — key expression (defaults to `"$eventSourceId"`)
    * `:set`, `:add`, `:subtract` — property mappings

  ### `removed_with/2`

  Removes the model instance when the given event occurs.

      removed_with MyApp.Events.AccountClosed,
        []

  Options:
    * `:key` — key expression (defaults to `"$eventSourceId"`)
    * `:parent_key` — parent key for nested models

  ### `removed_with_join/2`

  Removes the model instance when a secondary event — from a different event source — matches it
  by a property instead of by the model's own key. Mirrors the .NET client's
  `RemovedWithJoin<TEvent>` attribute.

      removed_with_join MyApp.Events.AccountFlaggedForClosure,
        key: :account_id

  Options:
    * `:key` — the property on the event that identifies the instance to remove.
      Defaults to `"$eventSourceId"`.

  ### `clear_with/2`

  Sets a field back to no value when the given event occurs — sugar for
  `from event, clear: [...]`.

      clear_with MyApp.Events.DiscountRemoved, [:discount_code]

  Equivalent to:

      from MyApp.Events.DiscountRemoved, clear: [:discount_code]

  Options:
    * `:key`, `:parent_key` — same as `from/2`

  ### `from_every/1`

  Applies property mappings on every event, regardless of type.

      from_every set: [last_activity: "Occurred"]

  For dictionary properties keyed by event context values:

      from_every increment: [event_counts: {:event_context, :type}]

  This increments a map field `event_counts` with keys derived from the event type
  identifier, producing one counter per distinct event type.

  Options:
    * `:set`, `:add`, `:subtract` — property mappings applied to every event
    * `:count` — field atom to increment by 1 on each event occurrence
    * `:increment` — keyword list for incrementing fields; use `{field: {:event_context, :property}}`
      for dictionary fields keyed by event context values
    * `:decrement` — keyword list for decrementing fields; use `{field: {:event_context, :property}}`
      for dictionary fields keyed by event context values

  ## Composite Keys

  Key parts use the same event-field atoms, explicit expression strings, and
  literals as other keys. Target names are preserved and parts are emitted in
  list order. A composite key requires a non-empty list of `{name, part}` pairs
  with string or atom names; nested composite keys are not supported.
  Event-context paths must be strings containing only letters, dots and
  parentheses, matching the kernel's accepted characters. Invalid keys raise
  `ArgumentError` identifying the read model and offending part.
  Paths are passed to the kernel unchanged, without adding method parentheses:

      from MyApp.Events.AccountOpened,
        key: {:composite, [
          {"Year", {:event_context, "Occurred.Year"}},
          {"Week", {:event_context, "Occurred.Week"}}
        ]},
        count: :transaction_count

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
  | `{:caused_by, :subject \| :name \| :user_name}` | A property of the identity that caused the event |
  | `1` | A literal integer constant |
  | `"$add(amount, balance)"` | An explicit Chronicle expression |

  ## Registering with Cratis.Chronicle.Client

      {Cratis.Chronicle.Client,
        ...
        read_models: [MyApp.ReadModels.Account]}

  ## Introspection

      MyApp.ReadModels.Account.__chronicle_read_model__(:id)
      MyApp.ReadModels.Account.__chronicle_read_model__(:from)
      MyApp.ReadModels.Account.__chronicle_read_model__(:join)
      MyApp.ReadModels.Account.__chronicle_read_model__(:removed_with)
      MyApp.ReadModels.Account.__chronicle_read_model__(:from_every)
      MyApp.ReadModels.Account.__chronicle_read_model__(:has_projection?)
      MyApp.ReadModels.Account.__chronicle_read_model__(:passive?)

  ## Passive Read Models

  Pass `passive: true` to mark a read model as passive. A passive projection does not
  actively observe events and never writes to a materialized sink — its instances are
  resolved on demand via immediate projection when looked up by id. This is useful for
  read models that only need to be queried by key (for example, from within a reactor).

      defmodule MyApp.ReadModels.Application do
        use Cratis.Chronicle.ReadModels.ReadModel, passive: true

        defstruct id: nil, name: nil

        from MyApp.Events.ApplicationCreated,
          set: [id: :event_source_id, name: :name]
      end
  """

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
      Module.register_attribute(__MODULE__, :chronicle_projection_from, accumulate: true)
      Module.register_attribute(__MODULE__, :chronicle_projection_join, accumulate: true)
      Module.register_attribute(__MODULE__, :chronicle_projection_removed_with, accumulate: true)

      Module.register_attribute(__MODULE__, :chronicle_projection_removed_with_join,
        accumulate: true
      )

      Module.register_attribute(__MODULE__, :chronicle_projection_from_every, accumulate: true)
      Module.register_attribute(__MODULE__, :chronicle_projection_no_auto_map, accumulate: true)
      Module.register_attribute(__MODULE__, :chronicle_projection_children, accumulate: true)
      Module.register_attribute(__MODULE__, :chronicle_pii, accumulate: true)
      Module.register_attribute(__MODULE__, :chronicle_encrypted, accumulate: true)
      Module.register_attribute(__MODULE__, :chronicle_subject, [])
      Module.register_attribute(__MODULE__, :chronicle_enters_on, accumulate: true)
      Module.register_attribute(__MODULE__, :chronicle_variant_identity, [])
      Module.register_attribute(__MODULE__, :chronicle_variant_key, [])

      @chronicle_read_model_id_source if Keyword.has_key?(opts, :id),
                                        do: :explicit,
                                        else: :derived
      @chronicle_read_model_id Keyword.get_lazy(opts, :id, fn ->
                                 Cratis.Chronicle.Ids.derive(__MODULE__, :read_model)
                               end)
      @chronicle_read_model_passive Keyword.get(opts, :passive, false)
      @chronicle_read_model_rewindable not Keyword.get(opts, :not_rewindable, false)
      @chronicle_read_model_event_sequence Keyword.get(opts, :event_sequence, "event-log")
      @chronicle_variant_identity nil
      @chronicle_variant_key nil

      import Cratis.Chronicle.ReadModels.ReadModel,
        only: [
          from: 1,
          from: 2,
          join: 2,
          removed_with: 2,
          removed_with_join: 1,
          removed_with_join: 2,
          clear_with: 2,
          clear_with: 3,
          from_every: 1,
          no_auto_map: 0,
          no_auto_map: 1,
          variant_of: 2,
          enters_on: 1,
          enters_on: 2
        ]

      import Cratis.Chronicle.Projections.Children, only: [children: 2, children: 3]
      import Cratis.Chronicle.Compliance, only: [subject: 1]
      import Cratis.Chronicle.Schema, only: [schema: 1]

      @before_compile Cratis.Chronicle.ReadModels.ReadModel
    end
  end

  @doc """
  Declares how an event maps onto this read model.

  See the `Cratis.Chronicle.ReadModels.ReadModel` module documentation for full options.
  """
  defmacro from(event_module, opts \\ []) do
    Validation.reject_duplicate_properties!(
      Macro.to_string(event_module),
      opts,
      __CALLER__.module,
      __CALLER__
    )

    quote do
      @chronicle_projection_from {unquote(event_module), unquote(opts)}
    end
  end

  @doc """
  Declares a join from a secondary event onto this read model.

  See the `Cratis.Chronicle.ReadModels.ReadModel` module documentation for full options.
  """
  defmacro join(event_module, opts) do
    Validation.require_on!(Macro.to_string(event_module), opts, __CALLER__.module, __CALLER__)

    Validation.reject_duplicate_properties!(
      Macro.to_string(event_module),
      opts,
      __CALLER__.module,
      __CALLER__
    )

    quote do
      @chronicle_projection_join {unquote(event_module), unquote(opts)}
    end
  end

  @doc """
  Declares that this model is removed when the given event occurs.

  See the `Cratis.Chronicle.ReadModels.ReadModel` module documentation for full options.
  """
  defmacro removed_with(event_module, opts \\ []) do
    quote do
      @chronicle_projection_removed_with {unquote(event_module), unquote(opts)}
    end
  end

  @doc """
  Declares that this model is removed when a secondary event matches it by a property, instead
  of by its own key.

  See the `Cratis.Chronicle.ReadModels.ReadModel` module documentation for full options.
  """
  defmacro removed_with_join(event_module, opts \\ []) do
    quote do
      @chronicle_projection_removed_with_join {unquote(event_module), unquote(opts)}
    end
  end

  @doc """
  Sets a field back to no value when the given event occurs. Sugar for `from event, clear: [...]`.

  See the `Cratis.Chronicle.ReadModels.ReadModel` module documentation for full options.
  """
  defmacro clear_with(event_module, fields, opts \\ []) do
    merged = Keyword.put(opts, :clear, fields)

    Validation.reject_duplicate_properties!(
      Macro.to_string(event_module),
      merged,
      __CALLER__.module,
      __CALLER__
    )

    quote do
      @chronicle_projection_from {unquote(event_module), unquote(merged)}
    end
  end

  @doc """
  Applies property mappings on every event, regardless of type.

  See the `Cratis.Chronicle.ReadModels.ReadModel` module documentation for full options.
  """
  defmacro from_every(opts) do
    Validation.reject_duplicate_properties!("from_every", opts, __CALLER__.module, __CALLER__)

    quote do
      @chronicle_projection_from_every unquote(opts)
    end
  end

  @doc """
  Declares this read model to be one of several mutually exclusive representations of the same
  logical entity. Entering one variant removes the entity from every sibling variant of the same
  identity.

      variant_of MyApp.ReadModels.WorkItem, key: :id

  Options:
    * `:key` — **(required)** the field on this variant used as its own key, and as the
      correlation property for reclassified joins.
  """
  defmacro variant_of(identity_module, opts) do
    quote do
      @chronicle_variant_identity unquote(identity_module)
      @chronicle_variant_key unquote(Keyword.fetch!(opts, :key))
    end
  end

  @doc """
  Names an event that may create or resurrect this read model variant. Repeatable — a variant
  may enter on more than one event. Every other event this variant projects from (whether
  declared with `from/2` directly, or merged in from a `Cratis.Chronicle.Projections.GlobalHandler`) is
  automatically reclassified into an update-only join: it can bring an already-active instance
  up to date, but it can never create or resurrect one.

      enters_on MyApp.Events.IssueCreated

  Options:
    * `:key` — event property used as the key for this entering event. Defaults to
      `:event_source_id`.
  """
  defmacro enters_on(event_module, opts \\ []) do
    quote do
      @chronicle_enters_on {unquote(event_module), unquote(opts)}
    end
  end

  @doc """
  Disables Chronicle's automatic mapping of matching event property names onto this read model.

  Called with no arguments it turns AutoMap off for the whole projection, so every property has
  to be mapped explicitly. Called with a list of fields it leaves AutoMap on but excludes just
  those fields, which is what you want when a single property is set from something other than
  the event property that happens to share its name.

      no_auto_map()
      no_auto_map([:balance, :status])

  Without either, AutoMap is left at the kernel's default and cannot be turned off.
  """
  defmacro no_auto_map do
    quote do
      @chronicle_projection_no_auto_map :all
    end
  end

  @doc """
  Excludes specific fields from Chronicle's automatic property mapping.

  See `no_auto_map/0` for the whole-projection form.
  """
  defmacro no_auto_map(fields) do
    quote do
      @chronicle_projection_no_auto_map unquote(fields)
    end
  end

  @doc """
  Resolves accumulated `no_auto_map` declarations into the AutoMap setting and the excluded fields.

  Returns `{:disabled, []}` when AutoMap is off for the whole projection, `{:enabled, fields}`
  when specific fields are excluded, and `{:inherit, []}` when nothing was declared - which
  leaves the kernel's own default in place, exactly as before this could be declared at all.
  """
  @spec resolve_no_auto_map([:all | [atom()]]) :: {:inherit | :enabled | :disabled, [atom()]}
  def resolve_no_auto_map([]), do: {:inherit, []}

  def resolve_no_auto_map(declarations) do
    if Enum.member?(declarations, :all) do
      {:disabled, []}
    else
      {:enabled, declarations |> Enum.reverse() |> List.flatten() |> Enum.uniq()}
    end
  end

  defmacro __before_compile__(env) do
    Cratis.Chronicle.Schema.require_schema!(env, "a read model")
    validate_struct_fields!(env)

    quote do
      @doc false
      def __chronicle_read_model__(:id), do: @chronicle_read_model_id
      def __chronicle_read_model__(:id_source), do: @chronicle_read_model_id_source

      def __chronicle_read_model__(:from),
        do: @chronicle_projection_from |> Enum.reverse()

      def __chronicle_read_model__(:join),
        do: @chronicle_projection_join |> Enum.reverse()

      def __chronicle_read_model__(:removed_with),
        do: @chronicle_projection_removed_with |> Enum.reverse()

      def __chronicle_read_model__(:removed_with_join),
        do: @chronicle_projection_removed_with_join |> Enum.reverse()

      def __chronicle_read_model__(:children),
        do: @chronicle_projection_children |> Enum.reverse()

      def __chronicle_read_model__(:from_every),
        do: @chronicle_projection_from_every |> Enum.reverse()

      def __chronicle_read_model__(:has_projection?),
        do: not Enum.empty?(@chronicle_projection_from)

      def __chronicle_read_model__(:passive?), do: @chronicle_read_model_passive

      def __chronicle_read_model__(:rewindable?), do: @chronicle_read_model_rewindable

      def __chronicle_read_model__(:event_sequence), do: @chronicle_read_model_event_sequence

      def __chronicle_read_model__(:no_auto_map),
        do:
          Cratis.Chronicle.ReadModels.ReadModel.resolve_no_auto_map(
            @chronicle_projection_no_auto_map
          )

      def __chronicle_read_model__(:pii), do: Enum.reverse(@chronicle_pii)

      def __chronicle_read_model__(:encrypted), do: Enum.reverse(@chronicle_encrypted)

      def __chronicle_read_model__(:subject), do: @chronicle_subject

      def __chronicle_read_model__(:variant_identity), do: @chronicle_variant_identity

      def __chronicle_read_model__(:variant_key), do: @chronicle_variant_key

      def __chronicle_read_model__(:enters_on), do: @chronicle_enters_on |> Enum.reverse()

      @doc false
      def __chronicle_pii__, do: Enum.reverse(@chronicle_pii)

      @doc false
      def __chronicle_encrypted__, do: Enum.reverse(@chronicle_encrypted)
    end
  end

  # Validates, while the read model module is still compiling, that every `from`/`join` property
  # target and every `children` collection name names a real struct field. By `__before_compile__`
  # time `defstruct` has already run, so `Macro.struct!/2` can resolve the field list without the
  # module being fully loaded yet.
  defp validate_struct_fields!(env) do
    struct_fields =
      env.module
      |> Macro.struct!(env)
      |> Map.keys()
      |> List.delete(:__struct__)

    from = Module.get_attribute(env.module, :chronicle_projection_from) || []
    join = Module.get_attribute(env.module, :chronicle_projection_join) || []
    children = Module.get_attribute(env.module, :chronicle_projection_children) || []

    for {_event, opts} <- from ++ join,
        field <- Validation.property_targets(opts) do
      Validation.require_struct_field!(field, struct_fields, env.module, env, "target property")
    end

    for {name, _opts, _decls} <- children do
      Validation.require_struct_field!(
        name,
        struct_fields,
        env.module,
        env,
        "children collection"
      )
    end

    :ok
  end
end
