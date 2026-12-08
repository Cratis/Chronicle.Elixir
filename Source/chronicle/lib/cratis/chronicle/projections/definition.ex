# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Projections.Definition do
  @moduledoc """
  A projection as a value: how events map onto a read model, built with a pipeline.

  A read model, a declarative projection and a global handler each implement `define/1`, which
  receives an empty definition and returns it with its mappings:

      defmodule MyApp.ReadModels.Account do
        use Cratis.Chronicle.ReadModels.ReadModel

        schema do
          field :owner_name, :string
          field :balance, :integer
        end

        @impl true
        def define(projection) do
          projection
          |> from(MyApp.Events.AccountOpened, set: [balance: :initial_balance])
          |> from(MyApp.Events.FundsDeposited, add: [balance: :amount])
          |> removed_with(MyApp.Events.AccountClosed)
        end
      end

  The functions are imported into those modules. A definition is checked when its module
  compiles: a property mapped twice from one event, a mapping onto a field the read model does
  not have, a root `join/3` without `:on` or `children/4` without `:identified_by` fail
  compilation.

  The options of each function, and the expressions they take, are described on
  `Cratis.Chronicle.ReadModels.ReadModel`.
  """

  alias Cratis.Chronicle.Projections.Children.Ordering
  alias Cratis.Chronicle.Projections.Validation

  defstruct model: nil,
            scope: :root,
            from: [],
            join: [],
            removed_with: [],
            removed_with_join: [],
            from_every: [],
            no_auto_map: [],
            children: [],
            variant_identity: nil,
            variant_key: nil,
            enters_on: []

  @typedoc "A projection definition."
  @type t :: %__MODULE__{
          model: module() | nil,
          scope: :root | :children,
          from: [{module(), keyword()}],
          join: [{module(), keyword()}],
          removed_with: [{module(), keyword()}],
          removed_with_join: [{module(), keyword()}],
          from_every: [keyword()],
          no_auto_map: [:all | [atom()]],
          children: [{atom(), keyword(), [tuple()]}],
          variant_identity: module() | nil,
          variant_key: atom() | nil,
          enters_on: [{module(), keyword()}]
        }

  @doc "An empty definition for `model`."
  @spec new(module() | nil) :: t()
  def new(model), do: %__MODULE__{model: model}

  @doc "Maps properties from `event` onto the read model."
  @spec from(t(), module(), keyword()) :: t()
  def from(%__MODULE__{} = definition, event, opts \\ []) do
    # One mapping per event type: another `from/3` of the same event adds to it, so the declarations
    # of a read model (`set_from:` on its fields) and its `define/1` pipeline can both map an event.
    opts =
      case List.keyfind(definition.from, event, 0) do
        {^event, existing} -> Cratis.Chronicle.Projections.ModelBound.merge(existing, opts)
        nil -> opts
      end

    Validation.reject_duplicate_properties!(inspect(event), opts, definition.model, nil)

    case List.keyfind(definition.from, event, 0) do
      nil -> append(definition, :from, {event, opts})
      _existing -> %{definition | from: List.keyreplace(definition.from, event, 0, {event, opts})}
    end
  end

  @doc "Joins `event` onto the read model by a matching property (`:on`)."
  @spec join(t(), module(), keyword()) :: t()
  def join(%__MODULE__{} = definition, event, opts) do
    if definition.scope == :root,
      do: Validation.require_on!(inspect(event), opts, definition.model, nil)

    Validation.reject_duplicate_properties!(inspect(event), opts, definition.model, nil)
    append(definition, :join, {event, opts})
  end

  @doc "Removes the read model instance when `event` occurs."
  @spec removed_with(t(), module(), keyword()) :: t()
  def removed_with(%__MODULE__{} = definition, event, opts \\ []),
    do: append(definition, :removed_with, {event, opts})

  @doc """
  Removes the read model instance when `event` matches it by a property, instead of by its own
  key.
  """
  @spec removed_with_join(t(), module(), keyword()) :: t()
  def removed_with_join(%__MODULE__{} = definition, event, opts \\ []),
    do: append(definition, :removed_with_join, {event, opts})

  @doc "Sets `fields` back to no value when `event` occurs: `from(event, clear: fields)`."
  @spec clear_with(t(), module(), [atom()], keyword()) :: t()
  def clear_with(%__MODULE__{} = definition, event, fields, opts \\ []),
    do: from(definition, event, Keyword.put(opts, :clear, fields))

  @doc "Applies property mappings on every event, regardless of type."
  @spec from_every(t(), keyword()) :: t()
  def from_every(%__MODULE__{} = definition, opts) do
    Validation.reject_duplicate_properties!("from_every", opts, definition.model, nil)
    append(definition, :from_every, opts)
  end

  @doc """
  Turns off Chronicle's automatic mapping of event properties onto read model properties with
  the same name: for the whole projection, or for the given `fields` only.
  """
  @spec no_auto_map(t(), [atom()] | :all) :: t()
  def no_auto_map(%__MODULE__{} = definition, fields \\ :all) do
    root_only!(definition, "no_auto_map")
    append(definition, :no_auto_map, fields)
  end

  @doc """
  Declares a child collection `name`: a list on the read model that grows, changes and shrinks as
  events arrive. `build` receives an empty child definition and returns it with its mappings:

      |> children(:items, [identified_by: :item_id], fn items ->
        items
        |> from(MyApp.Events.ItemAdded, key: :item_id, set: [name: :name])
        |> removed_with(MyApp.Events.ItemRemoved, key: :item_id)
      end)

  Options: `:identified_by` (required, the property identifying a child), `:prepend` or
  `:order_by` to place new children. A `join/3` inside a child collection joins on
  `:identified_by`.
  """
  @spec children(t(), atom(), keyword(), (t() -> t())) :: t()
  def children(%__MODULE__{} = definition, name, opts, build) when is_function(build, 1) do
    Validation.require_identified_by!(name, opts, definition.model, nil)
    Ordering.validate!(name, opts, nil)

    child = build.(%__MODULE__{model: definition.model, scope: :children})

    unless match?(%__MODULE__{}, child) do
      raise ArgumentError,
            "the function given to children #{inspect(name)} must return the child definition"
    end

    append(definition, :children, {name, opts, declarations(child)})
  end

  @doc """
  Declares a child collection that only grows from a single event:

      |> children(:entries, from: MyApp.Events.EntryAdded, identified_by: :entry_id,
           key: :entry_id, set: [name: :name])

  Sugar for `children/4` with one `from/3`.
  """
  @spec children(t(), atom(), keyword()) :: t()
  def children(%__MODULE__{} = definition, name, opts) do
    {event, opts} = Keyword.pop!(opts, :from)
    {children_opts, from_opts} = Keyword.split(opts, [:identified_by | Ordering.options()])
    children(definition, name, children_opts, &from(&1, event, from_opts))
  end

  @doc """
  Declares the read model one of several mutually exclusive representations of `identity`.
  Entering one variant removes the entity from every sibling variant. `:key` (required) is the
  variant's own key property.
  """
  @spec variant_of(t(), module(), keyword()) :: t()
  def variant_of(%__MODULE__{} = definition, identity, opts) do
    root_only!(definition, "variant_of")
    %{definition | variant_identity: identity, variant_key: Keyword.fetch!(opts, :key)}
  end

  @doc """
  Names an event that may create or resurrect this variant. Every other event the variant
  projects from becomes an update-only join. `:key` defaults to `:event_source_id`.
  """
  @spec enters_on(t(), module(), keyword()) :: t()
  def enters_on(%__MODULE__{} = definition, event, opts \\ []) do
    root_only!(definition, "enters_on")
    append(definition, :enters_on, {event, opts})
  end

  @doc """
  Whether `definition` maps anything: a read model whose `define/1` adds nothing registers no
  projection.
  """
  @spec mappings?(t()) :: boolean()
  def mappings?(%__MODULE__{} = definition),
    do: %{definition | model: nil, scope: :root} != %__MODULE__{}

  @doc false
  # The definition `module` declares with `define/1` for `model`, or an empty one. It is built
  # once per compiled version of the module: registration reads it many times, and `define/1`
  # must give the definition that was checked when the module compiled.
  @spec of(module(), module() | nil) :: t()
  def of(module, model) do
    key = {__MODULE__, module, model, module.module_info(:md5)}

    case :persistent_term.get(key, nil) do
      nil ->
        definition = build(module, model)
        :persistent_term.put(key, definition)
        definition

      definition ->
        definition
    end
  end

  # A model-bound read model starts from what its type and fields declare (see
  # `Cratis.Chronicle.Projections.ModelBound`); `define/1` adds to it.
  defp build(module, model) do
    start =
      if module == model and function_exported?(module, :__chronicle_type_mappings__, 0),
        do: Cratis.Chronicle.Projections.ModelBound.definition(module),
        else: new(model)

    if function_exported?(module, :define, 1) do
      case module.define(start) do
        %__MODULE__{} = definition ->
          definition

        other ->
          raise ArgumentError,
                "#{inspect(module)}.define/1 must return the projection definition, got: " <>
                  inspect(other)
      end
    else
      start
    end
  end

  @doc false
  # Runs `define/1` when `env.module` compiles, so a mistake in it fails compilation, and checks
  # every mapped property and child collection against the read model's fields.
  @spec check!(Macro.Env.t(), module() | nil) :: :ok
  def check!(env, model) do
    definition = build(env.module, model)

    if model && function_exported?(model, :__struct__, 0) do
      fields = model.__struct__() |> Map.keys() |> List.delete(:__struct__)

      for {_event, opts} <- definition.from ++ definition.join,
          field <- Validation.property_targets(opts) do
        Validation.require_struct_field!(field, fields, model, nil, "target property")
      end

      for {name, _opts, _declarations} <- definition.children do
        Validation.require_struct_field!(name, fields, model, nil, "children collection")
      end
    end

    :ok
  rescue
    error in [ArgumentError, KeyError] ->
      raise CompileError,
        file: env.file,
        line: env.line,
        description: "#{inspect(env.module)}: " <> Exception.message(error)
  end

  defp append(definition, key, entry), do: Map.update!(definition, key, &(&1 ++ [entry]))

  defp root_only!(%__MODULE__{scope: :root}, _function), do: :ok

  defp root_only!(%__MODULE__{}, function) do
    raise ArgumentError,
          "#{function} applies to the whole projection and cannot be used inside children"
  end

  # The declarations of a child collection, in the shape `Cratis.Chronicle.Projections.Children`
  # builds the kernel's children definition from.
  defp declarations(child) do
    Enum.map(child.from, fn {event, opts} -> {:from, event, opts} end) ++
      Enum.map(child.join, fn {event, opts} -> {:join, event, opts} end) ++
      Enum.map(child.removed_with, fn {event, opts} -> {:removed_with, event, opts} end) ++
      Enum.map(child.removed_with_join, fn {event, opts} -> {:removed_with_join, event, opts} end) ++
      Enum.map(child.from_every, &{:from_every, &1}) ++
      Enum.map(child.children, fn {name, opts, nested} -> {:children, name, opts, nested} end)
  end
end
