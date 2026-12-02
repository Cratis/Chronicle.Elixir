# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Projections.ModelBound do
  @moduledoc """
  Builds a read model's projection from what its type and its fields declare, the counterpart of
  the .NET model-bound projection attributes.

  A read model says where its values come from on the type (`from_event/2`,
  `removed_with_event/2`) and on its fields (`set_from:`, `set_value:`, `count:`, `children_from:`,
  ...). This module reads those declarations and returns the
  `Cratis.Chronicle.Projections.Definition` they amount to. The fluent `define/1` then adds to it, so
  a read model can use both: declarations for what a field says in one line, the pipeline for what
  needs more.

  A child type (the `{:list, Child}` a `children_from:` field holds) is read the same way: its
  fields' options and its type-level declarations map the events of its collection.

  The declarations are described on `Cratis.Chronicle.ReadModels.ReadModel`.
  """

  alias Cratis.Chronicle.Projections.Definition

  @operations [:set, :set_once, :add, :subtract, :count, :increment, :decrement, :clear]

  @doc """
  The definition `module` declares on its type and fields, or an empty one when it declares nothing.
  """
  @spec definition(module(), module() | nil) :: Definition.t()
  def definition(module, model \\ nil) do
    declared = collect(module)

    Definition.new(model || module)
    |> add_events(declared)
    |> add_every(declared)
    |> add_joins(declared, :root)
    |> add_removals(declared)
    |> add_variant(module)
    |> add_collections(module, declared)
    |> add_auto_map(module, declared)
  end

  # -- what a module declares -----------------------------------------------------------------------

  # The declarations of a type and its fields, in the order they were written.
  defp collect(module) do
    fields = fields(module)
    type = types(module)

    %{
      module: module,
      events:
        type_events(type)
        |> then(&Enum.reduce(fields, &1, fn field, acc -> field_events(field, acc) end)),
      every:
        for(
          field <- fields,
          {:from_every, source, property} <- field.mappings,
          do: {field.name, source, property}
        ),
      joins:
        for(
          field <- fields,
          {:join, event, opts} <- field.mappings,
          do: {field.name, event, opts}
        ),
      collections:
        for(
          field <- fields,
          specs = specs(field, :children_from),
          specs != [],
          do: {field, specs}
        ),
      removals: removals(type, :removed_with),
      join_removals: removals(type, :removed_with_join),
      excluded:
        for(
          field <- fields,
          mapping <- field.mappings,
          mapping in [:no_auto_map, :not_projected],
          do: field.name
        )
        |> Enum.uniq()
    }
  end

  defp fields(module) do
    if function_exported?(module, :__chronicle_schema__, 0),
      do: module.__chronicle_schema__(),
      else: []
  end

  defp types(module) do
    if function_exported?(module, :__chronicle_type_mappings__, 0),
      do: module.__chronicle_type_mappings__(),
      else: []
  end

  defp specs(field, kind), do: for({^kind, event, opts} <- field.mappings, do: {event, opts})

  # Type-level `from_event` entries come first: they say which events create or update the instance
  # and under which key.
  defp type_events(type) do
    Enum.reduce(type, [], fn
      {:from_event, event, opts}, acc -> merge_event(acc, event, key_options(opts))
      _other, acc -> acc
    end)
  end

  defp key_options(opts) do
    keys = for {name, value} <- opts, name in [:key, :parent_key], do: {name, value}

    case Keyword.fetch(opts, :constant_key) do
      # A shared instance: the key is a constant, which the kernel reads as `$value(...)`.
      {:ok, constant} -> Keyword.put(keys, :key, "$value(#{constant})")
      :error -> keys
    end
  end

  defp field_events(%{name: name, mappings: mappings}, acc) do
    Enum.reduce(mappings, acc, fn
      {:set_from, event, source, once?}, acc ->
        merge_event(acc, event, [{operation(once?), [{name, source || name}]}])

      {:set_value, event, constant}, acc ->
        merge_event(acc, event, set: [{name, {:value, constant}}])

      {:set_from_context, event, property, once?}, acc ->
        merge_event(acc, event, [{operation(once?), [{name, context(property || name)}]}])

      {:set_from_event_source_id, event, once?}, acc ->
        merge_event(acc, event, [{operation(once?), [{name, :event_source_id}]}])

      {:add_from, event, source}, acc ->
        merge_event(acc, event, add: [{name, source || name}])

      {:subtract_from, event, source}, acc ->
        merge_event(acc, event, subtract: [{name, source || name}])

      {kind, event}, acc when kind in [:increment, :decrement, :count] ->
        merge_event(acc, event, [{kind, [name]}])

      {:clear_with, event}, acc ->
        merge_event(acc, event, clear: [name])

      _other, acc ->
        acc
    end)
  end

  defp operation(true), do: :set_once
  defp operation(false), do: :set

  # `:occurred` is the context's own shorthand; anything else is a context property, an atom in
  # snake_case or a path such as "Occurred.Week".
  # `:caused_by` is the name of who caused the event; `:caused_by_subject` and `:caused_by_user_name` are
  # the other properties of that identity.
  defp context(:occurred), do: :occurred
  defp context(:caused_by), do: {:caused_by, :name}
  defp context(:caused_by_subject), do: {:caused_by, :subject}
  defp context(:caused_by_user_name), do: {:caused_by, :user_name}
  defp context(property), do: {:event_context, property}

  # `removed_with` on a type removes the instance. On a collection field it removes a child, which
  # `child_definition/6` reads.
  defp removals(type, kind), do: for({^kind, event, opts} <- type, do: {nil, event, opts})

  # Events in the order they first appear; the options of an event are merged.
  defp merge_event(events, event, opts) do
    case List.keyfind(events, event, 0) do
      nil -> events ++ [{event, opts}]
      {^event, existing} -> List.keyreplace(events, event, 0, {event, merge(existing, opts)})
    end
  end

  @doc false
  # Merges the options of two mappings of one event: the operations add up, a key replaces.
  @spec merge(keyword(), keyword()) :: keyword()
  def merge(existing, added) do
    Enum.reduce(added, existing, fn {name, value}, acc ->
      if name in @operations do
        Keyword.update(acc, name, List.wrap(value), &(List.wrap(&1) ++ List.wrap(value)))
      else
        Keyword.put(acc, name, value)
      end
    end)
  end

  # -- into the definition --------------------------------------------------------------------------

  defp add_events(definition, %{events: events}) do
    Enum.reduce(events, definition, fn {event, opts}, acc -> Definition.from(acc, event, opts) end)
  end

  defp add_every(definition, %{every: []}), do: definition

  defp add_every(definition, %{every: every}) do
    Definition.from_every(definition,
      set:
        for(
          {field, source, property} <- every,
          do: {field, every_expression(source, field, property)}
        )
    )
  end

  defp every_expression(:context, field, nil), do: context(field)
  defp every_expression(:context, _field, property), do: context(property)
  defp every_expression(:property, field, nil), do: field
  defp every_expression(:property, _field, property), do: property

  # At the root a join names the property that holds the other source's id (the field itself when it
  # does not say); in a child the child's identity is what it joins on.
  defp add_joins(definition, %{joins: joins}, scope) do
    joins
    |> Enum.group_by(fn {field, event, opts} ->
      {event, on(scope, field, opts), Keyword.get(opts, :key)}
    end)
    |> Enum.reduce(definition, fn {{event, on, key}, entries}, acc ->
      set = for {field, _event, opts} <- entries, do: {field, Keyword.get(opts, :property, field)}
      opts = [set: set] ++ if(on, do: [on: on], else: []) ++ if(key, do: [key: key], else: [])
      Definition.join(acc, event, opts)
    end)
  end

  defp on(:root, field, opts), do: Keyword.get(opts, :on, field)
  defp on(:child, _field, opts), do: Keyword.get(opts, :on)

  defp add_removals(definition, %{removals: removals, join_removals: join_removals}) do
    definition =
      Enum.reduce(removals, definition, fn {_field, event, opts}, acc ->
        Definition.removed_with(acc, event, Keyword.take(opts, [:key, :parent_key]))
      end)

    Enum.reduce(join_removals, definition, fn {_field, event, opts}, acc ->
      Definition.removed_with_join(acc, event, Keyword.take(opts, [:key, :parent_key]))
    end)
  end

  # `variant_of` and `enters_on` on the type.
  defp add_variant(definition, module) do
    type = types(module)

    definition =
      Enum.reduce(type, definition, fn
        {:variant_of, identity, opts}, acc -> Definition.variant_of(acc, identity, opts)
        _other, acc -> acc
      end)

    Enum.reduce(type, definition, fn
      {:enters_on, event, opts}, acc -> Definition.enters_on(acc, event, opts)
      _other, acc -> acc
    end)
  end

  defp add_auto_map(definition, module, %{excluded: excluded}) do
    all? =
      function_exported?(module, :__chronicle_type_options__, 0) and
        Keyword.get(module.__chronicle_type_options__(), :no_auto_map, false)

    cond do
      all? -> Definition.no_auto_map(definition, :all)
      excluded != [] -> Definition.no_auto_map(definition, excluded)
      true -> definition
    end
  end

  # -- child collections ----------------------------------------------------------------------------

  defp add_collections(definition, module, %{collections: collections}) do
    Enum.reduce(collections, definition, fn {field, specs}, acc ->
      child = child_module!(module, field)
      options = collection_options(module, field, child, specs)

      Definition.children(
        acc,
        field.name,
        options,
        &child_definition(&1, module, field, child, specs, options)
      )
    end)
  end

  defp child_module!(module, %{name: name, type: type}) do
    case type do
      {:list, child} when is_atom(child) ->
        child

      other ->
        raise ArgumentError,
              "#{inspect(module)}.#{name} has children_from:, so it is a {:list, Child} field; it is #{inspect(other)}"
    end
  end

  # `identified_by`, `prepend` and `order_by` describe the collection, so they are read from any of its
  # specs; the first one that says wins.
  defp collection_options(module, field, child, specs) do
    declared =
      for {_event, opts} <- specs,
          option <- Keyword.take(opts, [:identified_by, :prepend, :order_by]),
          do: option

    declared = Enum.uniq_by(declared, &elem(&1, 0))

    if Keyword.has_key?(declared, :identified_by) do
      declared
    else
      Keyword.put(declared, :identified_by, identity(module, field, child, specs))
    end
  end

  # The child's identity: the property named like the `key:`, else `:id`. Name it with `identified_by:`
  # when neither is a field of the child.
  defp identity(module, field, child, specs) do
    names = Enum.map(fields(child), & &1.name)
    keys = for {_event, opts} <- specs, key = Keyword.get(opts, :key), is_atom(key), do: key
    candidates = keys ++ [:id]

    Enum.find(candidates, &(&1 in names)) ||
      raise ArgumentError,
            "#{inspect(module)}.#{field.name}: name the property that identifies a #{inspect(child)} with " <>
              "children_from: {Event, identified_by: :property}"
  end

  defp child_definition(builder, module, field, child, specs, options) do
    declared = collect(child)
    identified_by = Keyword.fetch!(options, :identified_by)

    # What the collection says about an event wins over what the child type says about it.
    spec_events =
      Enum.reduce(specs, declared.events, fn {event, opts}, acc ->
        merge_event(
          acc,
          event,
          Keyword.take(opts, [:key, :parent_key]) ++
            identity_mapping(declared, event, opts, identified_by)
        )
      end)

    builder
    |> add_child_events(spec_events, declared, identified_by)
    |> add_every(declared)
    |> add_joins(declared, :child)
    |> add_removals(%{
      removals: declared.removals ++ removals_of(module, field),
      join_removals: declared.join_removals ++ join_removals_of(module, field)
    })
    |> add_collections(child, declared)
  end

  defp removals_of(_module, field),
    do: for({event, opts} <- specs(field, :removed_with), do: {field.name, event, opts})

  defp join_removals_of(_module, field),
    do: for({event, opts} <- specs(field, :removed_with_join), do: {field.name, event, opts})

  defp add_child_events(builder, events, _declared, _identified_by) do
    Enum.reduce(events, builder, fn {event, opts}, acc -> Definition.from(acc, event, opts) end)
  end

  # A child is identified by the value its key names, unless the child maps that property itself.
  defp identity_mapping(declared, event, opts, identified_by) do
    already? =
      case List.keyfind(declared.events, event, 0) do
        {^event, existing} ->
          Enum.any?(@operations, fn op ->
            Enum.any?(List.wrap(Keyword.get(existing, op, [])), &(target(&1) == identified_by))
          end)

        nil ->
          false
      end

    if already?, do: [], else: [set: [{identified_by, Keyword.get(opts, :key, :event_source_id)}]]
  end

  defp target({field, _expression}), do: field
  defp target(field), do: field
end
