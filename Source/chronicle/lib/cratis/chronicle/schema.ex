# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Schema do
  @moduledoc """
  Declares the fields of an event type, a read model or a value object nested in one.

      defmodule MyApp.Events.CustomerRegistered do
        use Cratis.Chronicle.Events.EventType

        schema do
          field :name, :string
          field :email, :string, pii: "Customer email"
          field :credit_limit, :integer, default: 1_000
          field :tags, {:list, :string}
          field :address, MyApp.Address
          field :registered_at, :datetime
        end
      end

  The block defines the struct and its `t()` type, and records each field's type for the JSON
  schema Chronicle validates against and for decoding stored values back into structs.

  ## Types

  | Type | Default | Wire |
  |---|---|---|
  | `:string`, `:uuid` | `""` | string |
  | `:integer` | `0` | number |
  | `:float` | `0.0` | number |
  | `:boolean` | `false` | boolean |
  | `:datetime`, `:naive_datetime`, `:date`, `:time` | `nil` | ISO 8601 string |
  | `:map`, `{:map, type}` | `%{}` | object, keys are data |
  | `{:enum, [:draft, :published]}` | `nil` | the atom's name as a string |
  | `{:list, type}` | `[]` | array |
  | a `Cratis.Chronicle.Concept` | the concept's own default | its wrapped value |
  | another struct module | `nil` | object |

  ## Field options

    * `:default` — the value a new struct holds, overriding the type's default.
    * `:pii` — marks the field as personal data: `pii: true` or `pii: "why it is personal"`. See
      `Cratis.Chronicle.Compliance`.
    * `:encrypted` — encrypts the field at rest without it being personal data: `encrypted: true`
      (subject scope), a scope (`:subject`, `:namespace`, `:global`) or `{scope, "details"}`.
      See `Cratis.Chronicle.Confidentiality`.

  A field cannot be both `pii` and `encrypted`.

  On Chronicle 19.226.1 or later, event registration marks unformatted text, lists, objects and
  date/time fields with a `nil` default as nullable. It does not mark integers, booleans, UUIDs or
  enums. From 19.268.0, Chronicle records an explicit non-nil default for an added field and fills
  it into older events. Use a constant of the field's type, not a computed value such as the current
  time. For a `Decimal`, use a number for `:float` or a decimal string for `:string` instead. The
  kernel does not use member defaults on a wholly new nested struct; set a default on the struct
  field itself. Chronicle refuses later changes to recorded defaults; use a new generation instead.
  An added PII or encrypted field cannot have a non-nil default.

  In a read model (or a child type of one) a field also takes **projection options** that say where
  its value comes from: `set_from:`, `set_value:`, `set_from_context:`, `add_from:`, `count:`,
  `clear_with:`, `from_every:`, `join:`, `children_from:`, `removed_with:` and the others of
  `Cratis.Chronicle.Schema.Mappings`. They are the counterpart of the .NET model-bound
  projection attributes, and are described with the type-level `from_event/2` and
  `removed_with_event/2` on `Cratis.Chronicle.ReadModels.ReadModel`.

  ## Value objects

  A struct nested in an event or read model declares its fields the same way, so personal data
  several levels deep is still marked:

      defmodule MyApp.Address do
        use Cratis.Chronicle.Schema

        schema do
          field :street, :string, pii: true
          field :city, :string
        end
      end
  """

  alias Cratis.Chronicle.Schema.Mappings

  @primitives [
    :string,
    :uuid,
    :integer,
    :float,
    :boolean,
    :datetime,
    :naive_datetime,
    :date,
    :time,
    :map
  ]

  @typedoc "A field type. See the module documentation."
  @type type :: atom() | {:list, type()} | {:map, type()} | {:enum, [atom()]}

  @doc false
  defmacro __using__(_opts) do
    quote do
      Module.register_attribute(__MODULE__, :chronicle_pii, accumulate: true)
      Module.register_attribute(__MODULE__, :chronicle_encrypted, accumulate: true)
      Cratis.Chronicle.Schema.__register_type_mappings__(__MODULE__)

      import Cratis.Chronicle.Schema,
        only: [
          schema: 1,
          from_event: 1,
          from_event: 2,
          removed_with_event: 1,
          removed_with_event: 2,
          removed_with_join_event: 1,
          removed_with_join_event: 2,
          variant_of_identity: 2,
          enters_on_event: 1,
          enters_on_event: 2
        ]

      @before_compile {Cratis.Chronicle.Schema, :__before_compile_value_object__}
    end
  end

  @doc false
  # Registers the attributes the type-level mapping macros accumulate into.
  def __register_type_mappings__(module) do
    Module.register_attribute(module, :chronicle_type_mappings, accumulate: true)
  end

  @doc """
  Declares that the type is created or updated from `event`, the counterpart of the .NET
  `[FromEvent<TEvent>]` on the read model type. Same-named event properties are copied by
  AutoMap; properties that differ are mapped on the field (`set_from:`, `set_value:`, ...).

      defmodule MyApp.ReadModels.Order do
        use Cratis.Chronicle.ReadModels.ReadModel

        from_event MyApp.Events.OrderPlaced
        from_event MyApp.Events.PaymentReceived, key: :order_id

        schema do
          ...
        end
      end

  Options:

    * `:key` — the event property that holds the instance key; the event source id when omitted
    * `:constant_key` — a fixed key, so every `event` lands on one shared instance
    * `:parent_key` — on a child type, the event property that selects the parent instance
  """
  defmacro from_event(event, opts \\ []) do
    quote do
      @chronicle_type_mappings {:from_event, unquote(event), unquote(opts)}
    end
  end

  @doc """
  Deletes the instance when `event` occurs, the counterpart of the .NET `[RemovedWith<TEvent>]` on
  the read model type. `key:` names the event property that holds the instance key (the event
  source id when omitted); on a child type `parent_key:` selects the parent.
  """
  defmacro removed_with_event(event, opts \\ []) do
    quote do
      @chronicle_type_mappings {:removed_with, unquote(event), unquote(opts)}
    end
  end

  @doc """
  Makes the read model one variant of `identity`, the counterpart of the .NET `[VariantOf<TIdentity>]`.
  `key:` names the field that holds the identity's key. Pair it with `enters_on_event/2`.
  """
  defmacro variant_of_identity(identity, opts) do
    quote do
      @chronicle_type_mappings {:variant_of, unquote(identity), unquote(opts)}
    end
  end

  @doc """
  The event that makes an entity enter this variant, the counterpart of the .NET `[EntersOn<TEvent>]`.
  `key:` names the event property that holds the key when it is not the event source id.
  """
  defmacro enters_on_event(event, opts \\ []) do
    quote do
      @chronicle_type_mappings {:enters_on, unquote(event), unquote(opts)}
    end
  end

  @doc """
  Removes a child from every parent that holds it when `event` occurs, the counterpart of the .NET
  `[RemovedWithJoin<TEvent>]` on a child type.
  """
  defmacro removed_with_join_event(event, opts \\ []) do
    quote do
      @chronicle_type_mappings {:removed_with_join, unquote(event), unquote(opts)}
    end
  end

  @doc false
  defmacro __before_compile_value_object__(env) do
    Cratis.Chronicle.Schema.require_schema!(env, "a value object")

    quote do
      @doc false
      def __chronicle_pii__, do: Enum.reverse(@chronicle_pii)

      @doc false
      def __chronicle_encrypted__, do: Enum.reverse(@chronicle_encrypted)

      @doc false
      def __chronicle_type_mappings__, do: Enum.reverse(@chronicle_type_mappings)
    end
  end

  @doc """
  Declares the fields of the module. Takes `field/2` and `field/3` declarations.
  """
  defmacro schema(do: block) do
    typespec = typespec_fields(block)

    quote do
      if Module.get_attribute(__MODULE__, :chronicle_schema_fields) != nil do
        raise CompileError,
          file: __ENV__.file,
          line: __ENV__.line,
          description: "#{inspect(__MODULE__)} declares schema more than once"
      end

      Module.register_attribute(__MODULE__, :chronicle_schema_fields, accumulate: true)

      try do
        import Cratis.Chronicle.Schema, only: [field: 2, field: 3]
        unquote(block)
      after
        :ok
      end

      @chronicle_schema Enum.reverse(@chronicle_schema_fields)
      @chronicle_field_types Enum.map(@chronicle_schema, &{&1.name, &1.type})

      for %{name: name, pii: details} <- @chronicle_schema, details != nil do
        @chronicle_pii {name, details}
      end

      for %{name: name, encrypted: {scope, details}} <- @chronicle_schema do
        @chronicle_encrypted {name, scope, details}
      end

      defstruct Enum.map(@chronicle_schema, &{&1.name, &1.default})

      @type t :: %__MODULE__{unquote_splicing(typespec)}

      @doc false
      def __chronicle_schema__, do: @chronicle_schema

      @doc false
      def __chronicle_field_types__, do: @chronicle_field_types
    end
  end

  # The struct's typespec, read from the `field` calls of the block: the field types are only
  # values once the module body runs, but a typespec has to be written as code.
  defp typespec_fields(block) do
    {_, fields} =
      Macro.prewalk(block, [], fn
        {:field, _, [name, type | _]} = node, acc when is_atom(name) ->
          {node, [{name, typespec(type)} | acc]}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(fields)
  end

  defp typespec(type) when type in [:string, :uuid], do: quote(do: String.t())
  defp typespec(:integer), do: quote(do: integer())
  defp typespec(:float), do: quote(do: float())
  defp typespec(:boolean), do: quote(do: boolean())
  defp typespec(:datetime), do: quote(do: DateTime.t() | nil)
  defp typespec(:naive_datetime), do: quote(do: NaiveDateTime.t() | nil)
  defp typespec(:date), do: quote(do: Date.t() | nil)
  defp typespec(:time), do: quote(do: Time.t() | nil)
  defp typespec(:map), do: quote(do: map())
  defp typespec({:enum, _values}), do: quote(do: atom() | nil)
  defp typespec({:map, type}), do: quote(do: %{optional(String.t()) => unquote(typespec(type))})
  defp typespec({:list, type}), do: quote(do: [unquote(typespec(type))])
  defp typespec({:__aliases__, _, _} = module), do: quote(do: unquote(module).t() | nil)
  defp typespec(_other), do: quote(do: term())

  @doc """
  Declares a field of the given `type`. See the module documentation for types and options.
  """
  defmacro field(name, type, opts \\ []) do
    quote do
      @chronicle_schema_fields Cratis.Chronicle.Schema.__field__(
                                 __MODULE__,
                                 unquote(name),
                                 unquote(type),
                                 unquote(opts)
                               )
    end
  end

  @doc false
  @spec __field__(module(), atom(), type(), keyword()) :: map()
  def __field__(module, name, type, opts) when is_atom(name) do
    unless valid_type?(type) do
      raise ArgumentError,
            "#{inspect(module)}.#{name}: #{inspect(type)} is not a schema type. Use one of " <>
              "#{inspect(@primitives)}, {:list, type}, {:map, type}, {:enum, [atoms]} or a struct module"
    end

    unknown = Keyword.keys(opts) -- [:default, :pii, :encrypted | Mappings.options()]

    if unknown != [] do
      raise ArgumentError, "#{inspect(module)}.#{name}: unknown field options #{inspect(unknown)}"
    end

    pii = pii(Keyword.get(opts, :pii))
    encrypted = encrypted(module, name, Keyword.get(opts, :encrypted))

    if pii != nil and encrypted != nil do
      raise Cratis.Chronicle.Confidentiality.PiiAndEncryptedCombinedNotSupported, field: name
    end

    mappings = Mappings.normalize(module, name, opts)

    %{
      name: name,
      type: type,
      default: Keyword.get_lazy(opts, :default, fn -> default(type, mappings) end),
      declared_default?: Keyword.has_key?(opts, :default),
      pii: pii,
      encrypted: encrypted,
      mappings: mappings
    }
  end

  @doc false
  # Raised from an artifact's `__before_compile__` when it declared no schema.
  @spec require_schema!(Macro.Env.t(), String.t()) :: :ok
  def require_schema!(env, what) do
    if Module.get_attribute(env.module, :chronicle_schema) == nil do
      raise CompileError,
        file: env.file,
        line: env.line,
        description:
          "#{inspect(env.module)} is #{what} and declares its fields with schema do ... end. " <>
            "Chronicle 5.0 replaced defstruct and the types: option with it; see Cratis.Chronicle.Schema"
    end

    :ok
  end

  @doc "Whether `type` is a type a schema field accepts."
  @spec valid_type?(term()) :: boolean()
  def valid_type?(type) when type in @primitives, do: true
  def valid_type?({:list, type}), do: valid_type?(type)
  def valid_type?({:map, type}), do: valid_type?(type)

  def valid_type?({:enum, [_ | _] = values}),
    do: Enum.all?(values, &(is_atom(&1) and not is_nil(&1) and not is_boolean(&1)))

  def valid_type?(module) when is_atom(module), do: struct_module?(module)
  def valid_type?(_type), do: false

  @doc "The primitive schema types."
  @spec primitives() :: [atom()]
  def primitives, do: @primitives

  defp struct_module?(module) do
    case Code.ensure_compiled(module) do
      {:module, module} -> function_exported?(module, :__struct__, 0)
      {:error, _} -> false
    end
  end

  # A field that is set once or cleared starts without a value: the kernel only sets a once-field while
  # it has none, and clears to none, so a type default such as "" would count as a value.
  defp default(type, mappings) do
    if Enum.any?(mappings, &unset_start?/1), do: nil, else: default(type)
  end

  defp unset_start?({:set_from, _event, _property, true}), do: true
  defp unset_start?({:set_from_context, _event, _property, true}), do: true
  defp unset_start?({:set_from_event_source_id, _event, true}), do: true
  defp unset_start?({:clear_with, _event}), do: true
  defp unset_start?(_mapping), do: false

  defp default(type) when type in [:string, :uuid], do: ""
  defp default(:integer), do: 0
  defp default(:float), do: 0.0
  defp default(:boolean), do: false
  defp default(type) when type in [:datetime, :naive_datetime, :date, :time], do: nil
  defp default({:enum, _values}), do: nil
  defp default(:map), do: %{}
  defp default({:map, _type}), do: %{}
  defp default({:list, _type}), do: []

  defp default(module) do
    if function_exported?(module, :__chronicle_concept__, 1), do: struct(module), else: nil
  end

  defp pii(nil), do: nil
  defp pii(false), do: nil
  defp pii(true), do: ""
  defp pii(details) when is_binary(details), do: details

  defp encrypted(_module, _name, nil), do: nil
  defp encrypted(_module, _name, false), do: nil
  defp encrypted(_module, _name, true), do: {:subject, ""}

  defp encrypted(_module, _name, scope) when scope in [:subject, :namespace, :global],
    do: {scope, ""}

  defp encrypted(_module, _name, {scope, details})
       when scope in [:subject, :namespace, :global] and is_binary(details),
       do: {scope, details}

  defp encrypted(module, name, other) do
    raise ArgumentError,
          "#{inspect(module)}.#{name}: encrypted: takes true, :subject, :namespace, :global or " <>
            "{scope, details}, got: #{inspect(other)}"
  end
end
