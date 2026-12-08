# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Testing.Projections do
  @moduledoc """
  Evaluates the supported subset of a `Cratis.Chronicle.ReadModels.ReadModel`'s embedded
  projection declarations against events, in memory — for a spec that wants to
  assert on a projected read model without a kernel to run the real projection
  engine.

  Supports `from/2` (`:set`, `:set_once`, `:add`, `:subtract`, `:count`,
  `:increment`, `:decrement`, `:remove`, `:clear`) and auto-map, `from_every/1`, `removed_with/2`
  and `children/4` (child collections whose `from/3` and `removed_with/3` are keyed by a
  property of the event). Dictionary entries keyed by `{:event_content, property}` are evaluated.

  The values a mapping takes are the ones the kernel evaluates: an event field (`:amount`), the
  event source id, `:occurred`, `{:caused_by, _}`, `{:event_context, _}`, `{:value, constant}`,
  numbers and booleans, and the expression strings `"$value(x)"`, `"$null"`, `"$eventSourceId"`,
  `"$eventContext(Path)"` and `"$causedBy(name)"`. A value is converted to the type of the field it
  is set on, as the kernel does: an ISO 8601 string into a `:datetime`, a constant into a number,
  a boolean or an enum atom.

  What comes from the event context (`:occurred`, `{:caused_by, _}`, `{:event_context, _}`, and
  dictionary keys from the context) needs the context of the appended event: pass it as the fifth
  argument of `apply_event/5`. Without it those raise
  `Cratis.Chronicle.Testing.UnsupportedProjectionOperation`.

  `join/2`, `removed_with_join/2` and the variants need the server-side projection engine and raise
  `Cratis.Chronicle.Testing.UnsupportedProjectionOperation` — point a spec at a real
  kernel through `Cratis.Chronicle.Testing.Integration.setup_isolated_client/2` instead.
  """

  alias Cratis.Chronicle.Testing.Projections.{Dictionaries, Expressions}
  alias Cratis.Chronicle.Testing.UnsupportedProjectionOperation

  @doc """
  Applies `event` (appended for `event_source_id`, with `context`) to `instance` (or `nil`, for a
  new instance) according to `read_model_module`'s `from/2`, `from_every/1`, `children/4` and
  `removed_with/2` declarations.

  Returns `{:ok, instance}`, `{:ok, nil}` when no `from/2` matches the event (the
  instance is returned unchanged), or `:removed` when a `removed_with/2` matches.
  """
  @spec apply_event(
          module(),
          struct() | nil,
          struct(),
          String.t() | nil,
          Cratis.Chronicle.Events.EventContext.t() | nil
        ) :: {:ok, struct() | nil} | :removed
  def apply_event(read_model_module, instance, event, event_source_id \\ nil, context \\ nil) do
    ensure_supported!(read_model_module)
    event_module = event.__struct__

    env = %Expressions{
      event: event,
      event_source_id: event_source_id,
      context: context,
      read_model: read_model_module
    }

    cond do
      matches?(read_model_module, :removed_with, event_module) ->
        :removed

      true ->
        root = matching_opts(read_model_module, :from, event_module)
        every = read_model_module.__chronicle_read_model__(:from_every)

        # Only a `from/3` creates the read model; what an event maps without one, a child or
        # `from_every/1`, goes into one that is already there.
        if root == nil and instance == nil do
          {:ok, nil}
        else
          instance = instance || struct(read_model_module)

          instance =
            if root, do: apply_from(read_model_module, instance, root, env), else: instance

          instance =
            Enum.reduce(every, instance, &apply_from(read_model_module, &2, &1, env, false))

          {:ok, apply_children(read_model_module, instance, env)}
        end
    end
  end

  defp ensure_supported!(read_model_module) do
    Enum.each(
      [join: :join, removed_with_join: :removed_with_join],
      fn {key, operation} ->
        if read_model_module.__chronicle_read_model__(key) != [] do
          raise UnsupportedProjectionOperation,
            read_model: read_model_module,
            operation: operation
        end
      end
    )
  end

  defp matches?(read_model_module, declaration, event_module) do
    read_model_module.__chronicle_read_model__(declaration)
    |> Enum.any?(fn {module, _opts} -> module == event_module end)
  end

  defp matching_opts(read_model_module, declaration, event_module) do
    read_model_module.__chronicle_read_model__(declaration)
    |> Enum.find(fn {module, _opts} -> module == event_module end)
    |> case do
      nil -> nil
      {_module, opts} -> opts
    end
  end

  # `auto_map?` is off for `from_every`, which maps nothing by name.
  defp apply_from(model_module, instance, opts, env, auto_map? \\ true) do
    resolve = &Expressions.resolve(&1, env)
    entry = &Dictionaries.entry(&1, &2, env)

    instance
    |> apply_values(model_module, Keyword.get(opts, :set, []), entry, resolve, fn _current,
                                                                                  value ->
      value
    end)
    |> apply_values(model_module, Keyword.get(opts, :set_once, []), entry, resolve, &set_once/2)
    |> apply_values(model_module, Keyword.get(opts, :add, []), entry, resolve, &add_numeric/2)
    |> apply_values(
      model_module,
      Keyword.get(opts, :subtract, []),
      entry,
      resolve,
      &add_numeric(&1, negate(&2))
    )
    |> apply_counter(Keyword.get(opts, :count) |> List.wrap(), entry, 1)
    |> apply_counter(Keyword.get(opts, :increment, []), entry, 1)
    |> apply_counter(Keyword.get(opts, :decrement, []), entry, -1)
    |> apply_remove(Keyword.get(opts, :remove, []), entry)
    |> apply_clear(Keyword.get(opts, :clear, []))
    |> then(&if auto_map?, do: apply_auto_map(&1, model_module, env.event, opts), else: &1)
  end

  # Applies `combine.(current, value)` to every target of a set/set_once/add/subtract list. A target
  # is a property, or one entry of a dictionary property for an {:entry, key_source, expression}.
  defp apply_values(instance, model_module, fields, entry, resolve, combine) do
    Enum.reduce(fields, instance, fn
      {field, {:entry, key_source, expr}}, instance ->
        key = entry.(field, key_source)
        Dictionaries.update(instance, field, key, &combine.(&1, resolve.(expr)))

      {field, expr}, instance ->
        value = expr |> resolve.() |> Expressions.coerce(field_type(model_module, field))
        Map.put(instance, field, combine.(Map.get(instance, field), value))
    end)
  end

  defp field_type(module, field) do
    if function_exported?(module, :__chronicle_field_types__, 0),
      do: module.__chronicle_field_types__() |> Keyword.get(field),
      else: nil
  end

  defp apply_counter(instance, fields, entry, step) do
    Enum.reduce(fields, instance, fn field_or_pair, instance ->
      case Dictionaries.counter_target(field_or_pair) do
        {:entry, field, key_source} ->
          Dictionaries.update(instance, field, entry.(field, key_source), &add_numeric(&1, step))

        {:field, field} ->
          Map.update(instance, field, step, &add_numeric(&1, step))
      end
    end)
  end

  defp apply_remove(instance, fields, entry) do
    Enum.reduce(fields, instance, fn {field, key_source}, instance ->
      Dictionaries.remove(instance, field, entry.(field, key_source))
    end)
  end

  defp apply_clear(instance, fields) do
    fields
    |> List.wrap()
    |> Enum.reduce(instance, fn field, instance -> Map.put(instance, field, nil) end)
  end

  defp set_once(nil, value), do: value
  defp set_once(current, _value), do: current

  # Mirrors the kernel's own AutoMap rule: matching field names are copied from the event
  # unless a :set/:add/:subtract/:count/:increment/:decrement/:clear mapping already set them,
  # or the field is excluded via :no_auto_map.
  defp apply_auto_map(instance, model_module, event, opts) do
    {auto_map, excluded} = no_auto_map(model_module)

    explicit =
      Enum.flat_map([:set, :set_once, :add, :subtract, :remove, :clear], fn operation ->
        opts |> Keyword.get(operation, []) |> List.wrap()
      end)

    explicit_fields =
      MapSet.new(explicit, fn
        {field, _expr} -> field
        field -> field
      end)

    excluded = MapSet.new(excluded)

    if auto_map == :disabled do
      instance
    else
      model_fields =
        instance.__struct__.__struct__() |> Map.keys() |> List.delete(:__struct__) |> MapSet.new()

      event_fields = event.__struct__.__struct__() |> Map.keys() |> List.delete(:__struct__)

      event_fields
      |> Enum.filter(&MapSet.member?(model_fields, &1))
      |> Enum.reject(&(MapSet.member?(explicit_fields, &1) or MapSet.member?(excluded, &1)))
      |> Enum.reduce(instance, fn field, instance ->
        value = event |> Map.get(field) |> Expressions.coerce(field_type(model_module, field))
        Map.put(instance, field, value)
      end)
    end
  end

  # A child struct is not a read model, so it has no `no_auto_map` of its own.
  defp no_auto_map(module) do
    if function_exported?(module, :__chronicle_read_model__, 1),
      do: module.__chronicle_read_model__(:no_auto_map),
      else: {:inherit, []}
  end

  # -- children -------------------------------------------------------------------------------------

  defp apply_children(read_model_module, instance, env) do
    read_model_module.__chronicle_read_model__(:children)
    |> Enum.reduce(instance, fn {name, options, declarations}, instance ->
      apply_collection(instance, read_model_module, name, options, declarations, env)
    end)
  end

  defp apply_collection(instance, read_model_module, name, options, declarations, env) do
    event_module = env.event.__struct__
    child_module = child_module!(read_model_module, name)
    identified_by = Keyword.fetch!(options, :identified_by)

    Enum.reduce(declarations, instance, fn
      {:from, ^event_module, opts}, instance ->
        key = opts |> Keyword.get(:key, :event_source_id) |> Expressions.resolve(env)
        upsert(instance, name, child_module, identified_by, key, opts, options, env)

      {:removed_with, ^event_module, opts}, instance ->
        key = opts |> Keyword.get(:key, :event_source_id) |> Expressions.resolve(env)
        remove_child(instance, name, identified_by, key)

      {kind, ^event_module, _opts}, _instance when kind in [:join, :removed_with_join] ->
        raise UnsupportedProjectionOperation,
          read_model: read_model_module,
          operation: "#{kind} inside the children #{inspect(name)}"

      {:children, nested, _options, _declarations}, _instance ->
        raise UnsupportedProjectionOperation,
          read_model: read_model_module,
          operation: "the nested children #{inspect(nested)} inside #{inspect(name)}"

      _other, instance ->
        instance
    end)
  end

  defp child_module!(read_model_module, name) do
    case read_model_module.__chronicle_field_types__() |> Keyword.get(name) do
      {:list, module} when is_atom(module) ->
        module

      other ->
        raise ArgumentError,
              "#{inspect(read_model_module)}.#{name} holds the children, so it is a {:list, Module} " <>
                "field of the schema; it is #{inspect(other)}"
    end
  end

  defp upsert(instance, _name, _child_module, _identified_by, nil, _opts, _options, _env),
    do: instance

  defp upsert(instance, name, child_module, identified_by, key, opts, options, env) do
    children = Map.get(instance, name) || []
    key = Expressions.coerce(key, field_type(child_module, identified_by))
    position = Enum.find_index(children, &(Map.get(&1, identified_by) == key))

    child =
      case position do
        nil -> struct(child_module) |> Map.put(identified_by, key)
        index -> Enum.at(children, index)
      end

    child = apply_from(child_module, child, opts, env)

    updated =
      cond do
        position != nil -> List.replace_at(children, position, child)
        Keyword.get(options, :prepend) -> [child | children]
        true -> children ++ [child]
      end

    Map.put(instance, name, updated)
  end

  defp remove_child(instance, _name, _identified_by, nil), do: instance

  defp remove_child(instance, name, identified_by, key) do
    Map.update(instance, name, [], fn children ->
      Enum.reject(children || [], &(to_string(Map.get(&1, identified_by)) == to_string(key)))
    end)
  end

  defp add_numeric(nil, value), do: value

  defp add_numeric(current, value) when is_number(current) and is_number(value),
    do: current + value

  defp add_numeric(current, _value), do: current

  defp negate(value) when is_number(value), do: -value
  defp negate(value), do: value
end
