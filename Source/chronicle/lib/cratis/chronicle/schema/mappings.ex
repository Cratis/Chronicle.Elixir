# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Schema.Mappings do
  @moduledoc """
  The projection options of a schema field: where the field's value comes from.

  They are the Elixir counterpart of the .NET model-bound projection attributes
  (`[SetFrom<TEvent>]`, `[SetValue<TEvent>]`, `[Count<TEvent>]`, `[ChildrenFrom<TEvent>]`, ...), and
  they go on `field/3` of a read model, or of a child type a read model holds:

      field :name, :string, set_from: [CredentialAdded, {CredentialRenamed, :new_name}]

  A field names the events that feed it. `Cratis.Chronicle.Projections.ModelBound` turns them into
  the same `Cratis.Chronicle.Projections.Definition` the fluent `define/1` builds, so the two forms
  can be mixed. The options are described on `Cratis.Chronicle.ReadModels.ReadModel`.

  An event is written as a module. Where an option takes an event property, a bare module means
  "the property named like the field", and `{Module, :property}` names another one.
  """

  @options [
    :set_from,
    :set_value,
    :set_from_context,
    :set_from_event_source_id,
    :add_from,
    :subtract_from,
    :increment,
    :decrement,
    :count,
    :clear_with,
    :from_every,
    :join,
    :children_from,
    :removed_with,
    :removed_with_join,
    :no_auto_map,
    :not_projected
  ]

  @typedoc "One normalized mapping of a field."
  @type mapping ::
          {:set_from, module(), atom() | String.t() | nil, boolean()}
          | {:set_value, module(), term()}
          | {:set_from_context, module(), atom() | String.t() | nil, boolean()}
          | {:set_from_event_source_id, module(), boolean()}
          | {:add_from, module(), atom() | nil}
          | {:subtract_from, module(), atom() | nil}
          | {:increment | :decrement | :count | :clear_with, module()}
          | {:from_every, :context | :property, atom() | String.t() | nil}
          | {:join, module(), keyword()}
          | {:children_from | :removed_with | :removed_with_join, module(), keyword()}
          | :no_auto_map
          | :not_projected

  @doc "The field options that map events."
  @spec options() :: [atom()]
  def options, do: @options

  @doc false
  # The mappings the options of `field` declare, in a stable order.
  @spec normalize(module(), atom(), keyword()) :: [mapping()]
  def normalize(module, field, opts) do
    for option <- @options,
        Keyword.has_key?(opts, option),
        mapping <- one(module, field, option, Keyword.fetch!(opts, option)),
        do: mapping
  end

  # -- one option -----------------------------------------------------------------------------------

  defp one(module, field, :set_from, value),
    do: for(spec <- list(value), do: with_property(module, field, :set_from, spec, true))

  defp one(module, field, :set_from_context, value),
    do: for(spec <- list(value), do: with_property(module, field, :set_from_context, spec, true))

  defp one(module, field, :set_from_event_source_id, value) do
    for spec <- list(value) do
      {event, opts} = event_and_options(module, field, :set_from_event_source_id, spec)
      {:set_from_event_source_id, event, Keyword.get(opts, :set_once, false)}
    end
  end

  defp one(module, field, kind, value) when kind in [:add_from, :subtract_from] do
    for spec <- list(value) do
      case spec do
        {event, property} when is_atom(event) and is_atom(property) -> {kind, event, property}
        event when is_atom(event) -> {kind, event, nil}
        other -> invalid(module, field, kind, other)
      end
    end
  end

  defp one(module, field, :set_value, value) do
    for spec <- list(value) do
      case spec do
        {event, constant} when is_atom(event) -> {:set_value, event, constant}
        other -> invalid(module, field, :set_value, other)
      end
    end
  end

  defp one(module, field, kind, value)
       when kind in [:increment, :decrement, :count, :clear_with] do
    for spec <- list(value) do
      if is_atom(spec) and not is_nil(spec),
        do: {kind, spec},
        else: invalid(module, field, kind, spec)
    end
  end

  defp one(module, field, :from_every, value) do
    for spec <- every_specs(value) do
      case spec do
        {source, property}
        when source in [:context, :property] and (is_atom(property) or is_binary(property)) ->
          {:from_every, source, property}

        other ->
          invalid(module, field, :from_every, other)
      end
    end
  end

  defp one(module, field, kind, value)
       when kind in [:join, :children_from, :removed_with, :removed_with_join] do
    for spec <- list(value) do
      {event, opts} = event_and_options(module, field, kind, spec)
      {kind, event, opts}
    end
  end

  defp one(_module, _field, kind, true) when kind in [:no_auto_map, :not_projected], do: [kind]
  defp one(_module, _field, kind, false) when kind in [:no_auto_map, :not_projected], do: []
  defp one(module, field, kind, other), do: invalid(module, field, kind, other)

  # -- shapes ---------------------------------------------------------------------------------------

  # A field names one event or a list of them. A tuple is one entry, not a list.
  defp list(value) when is_list(value), do: value
  defp list(value), do: [value]

  # `from_every: [context: :occurred]` is a list of pairs; `from_every: {:context, :occurred}` is one.
  defp every_specs({source, _property} = pair) when source in [:context, :property], do: [pair]
  defp every_specs(value) when is_list(value), do: value
  defp every_specs(value), do: [value]

  # `Event`, `{Event, :property}`, `{Event, options}` and `{Event, :property, options}`.
  defp with_property(module, field, kind, spec, set_once?) do
    {event, property, opts} =
      case spec do
        event when is_atom(event) and not is_nil(event) ->
          {event, nil, []}

        {event, property} when is_atom(event) and (is_atom(property) or is_binary(property)) ->
          {event, property, []}

        {event, opts} when is_atom(event) and is_list(opts) ->
          {event, nil, opts}

        {event, property, opts} when is_atom(event) and is_list(opts) ->
          {event, property, opts}

        other ->
          invalid(module, field, kind, other)
      end

    if set_once?,
      do: {kind, event, property, Keyword.get(opts, :set_once, false)},
      else: {kind, event, property}
  end

  # `Event` and `{Event, options}`.
  defp event_and_options(module, field, kind, spec) do
    case spec do
      event when is_atom(event) and not is_nil(event) -> {event, []}
      {event, opts} when is_atom(event) and is_list(opts) -> {event, opts}
      other -> invalid(module, field, kind, other)
    end
  end

  defp invalid(module, field, kind, value) do
    raise ArgumentError,
          "#{inspect(module)}.#{field}: #{kind}: does not take #{inspect(value)}. " <>
            "See Cratis.Chronicle.Schema.Mappings for the shapes an event mapping takes."
  end
end
