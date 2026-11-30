# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Observers.BatchFunctions do
  @moduledoc false

  # Captures the batch functions of a reactor or reducer and checks them when the observer
  # registers.
  #
  # A batch function is a function preceded by one or more `@observes EventType` attributes,
  # the Elixir counterpart of .NET's `[Observes<TEvent>]`. `__on_definition__/6` runs for every
  # function the observer defines; when `@observes` values are pending it records the function
  # and the event types, and clears them so they only apply to that function.
  #
  # `validate!/2` enforces that each event type reaches exactly one function, with the same
  # rules as the .NET client, and raises the matching exception from Cratis.Chronicle.Observers.

  alias Cratis.Chronicle.Observers.{
    BatchFunctionObservesUnknownEventType,
    EventTypeObservedByMoreThanOneFunction,
    InvalidBatchFunction,
    ObservesOnlyOnBatchFunctions,
    ReducerHasMoreThanOneBatchFunction,
    ReducerMixesBatchAndPerEventFunctions
  }

  @typedoc "A captured batch function: its name, arity, kind and the event types it observes."
  @type captured :: {atom(), non_neg_integer(), :def | :defp | atom(), [module()]}

  @typedoc "The checked functions of an observer."
  @type t :: %{batch: [{atom(), [module()]}], per_event: [module()]}

  @doc false
  def __on_definition__(env, kind, name, args, guards, body) do
    record_per_event(env, kind, name, args, guards)
    record_batch(env, kind, name, args, guards, body)
  end

  # The per-event callback of each observer kind; the event types of each clause are read from the
  # struct pattern of its first argument.
  @per_event_callbacks %{reactor: [handle: 2, handle_replay: 2], reducer: [reduce: 3]}

  defp record_per_event(env, :def, name, [event | _] = args, guards) do
    observer = Module.get_attribute(env.module, :chronicle_observer_kind)

    if {name, length(args)} in Map.get(@per_event_callbacks, observer, []) and
         Module.get_attribute(env.module, :observes) == [] do
      event
      |> event_types_of(guards, env)
      |> Enum.each(&Module.put_attribute(env.module, :chronicle_per_event, &1))
    end
  end

  defp record_per_event(_env, _kind, _name, _args, _guards), do: :ok

  @doc false
  # The event structs a clause's first argument matches: `%Event{}`, or `%type{}` with a
  # `type in [EventA, EventB]` guard. A catch-all clause such as `_event` or a `%type{}` without
  # that guard handles no event type of its own.
  @spec event_types_of(Macro.t(), [Macro.t()], Macro.Env.t()) :: [module()]
  def event_types_of({:=, _, [left, right]}, guards, env),
    do: event_types_of(left, guards, env) ++ event_types_of(right, guards, env)

  def event_types_of({:%, _, [{variable, _, context}, _fields]}, guards, env)
      when is_atom(variable) and is_atom(context) do
    events =
      guards
      |> Enum.flat_map(&memberships(&1, variable))
      |> Enum.map(&Macro.expand(&1, env))
      |> Enum.filter(&is_atom/1)

    if events == [] and Enum.any?(guards, &mentions?(&1, variable)) do
      raise CompileError,
        file: env.file,
        line: env.line,
        description:
          "#{inspect(env.module)}: the events of a %#{variable}{} clause are read from a " <>
            "`#{variable} in [EventA, EventB]` guard with a literal list, joined with `and` if " <>
            "the guard has more; this guard has none, so the clause would handle no event"
    end

    events
  end

  def event_types_of({:%, _, [struct, _fields]}, _guards, env) do
    case Macro.expand(struct, env) do
      module when is_atom(module) -> [module]
      _ -> []
    end
  end

  def event_types_of(_pattern, _guards, _env), do: []

  # The modules of `variable in [...]` inside a guard, also when joined with `and`.
  defp memberships({:and, _, [left, right]}, variable),
    do: memberships(left, variable) ++ memberships(right, variable)

  defp memberships({:in, _, [{variable, _, _}, modules]}, variable) when is_list(modules),
    do: modules

  defp memberships(_guard, _variable), do: []

  defp mentions?(guard, variable) do
    {_, found?} =
      Macro.prewalk(guard, false, fn
        {^variable, _, context} = node, _ when is_atom(context) -> {node, true}
        node, found? -> {node, found?}
      end)

    found?
  end

  @doc false
  # The event types of the per-event clauses in the order they were defined, each once.
  @spec per_event([module()]) :: [module()]
  def per_event(recorded), do: recorded |> Enum.reverse() |> Enum.uniq()

  @doc false
  # `@handles` declared the event types of the per-event callbacks before 5.0; they are inferred
  # from the clauses now.
  @spec reject_handles!(Macro.Env.t()) :: :ok
  def reject_handles!(env) do
    case Module.get_attribute(env.module, :handles) do
      nil ->
        :ok

      _ ->
        raise CompileError,
          file: env.file,
          line: env.line,
          description:
            "#{inspect(env.module)}: @handles was removed in Chronicle 5.0. The events a " <>
              "reactor or reducer handles are read from the %Event{} pattern of each handle/2 " <>
              "or reduce/3 clause; delete the @handles attributes"
    end
  end

  defp record_batch(env, kind, name, args, _guards, _body) do
    case Module.get_attribute(env.module, :observes) do
      [] ->
        :ok

      # The functions the observer macros generate themselves.
      _observed when name in [:__chronicle_reactor__, :__chronicle_reducer__] ->
        :ok

      observed ->
        Module.delete_attribute(env.module, :observes)

        Module.put_attribute(
          env.module,
          :chronicle_batch_functions,
          {name, length(args), kind, Enum.reverse(observed)}
        )
    end
  end

  @doc """
  Merges captured entries that belong to the same function (`@observes` before more than one
  of its clauses), keeping the order functions were defined in.
  """
  @spec merge([captured()]) :: [captured()]
  def merge(captured) do
    captured
    |> Enum.reduce([], fn {name, arity, kind, observed}, acc ->
      case List.keyfind(acc, {name, arity}, 0) do
        nil ->
          [{{name, arity}, kind, observed} | acc]

        {key, existing_kind, existing} ->
          List.keyreplace(acc, key, 0, {key, existing_kind, existing ++ observed})
      end
    end)
    |> Enum.reverse()
    |> Enum.map(fn {{name, arity}, kind, observed} ->
      {name, arity, kind, Enum.uniq(observed)}
    end)
  end

  @doc """
  Checks the batch functions and per-event event types of a reactor or reducer module, raising
  when an event type would reach more than one function or a function has the wrong shape.
  """
  @spec validate!(:reactor | :reducer, module()) :: t()
  def validate!(:reactor, module) do
    check!(module, %{
      captured: module.__chronicle_reactor__(:batch_functions),
      per_event: module.__chronicle_reactor__(:per_event),
      per_event_callbacks: [handle: 2, handle_replay: 2],
      batch_arity: 2,
      batch_shape: "a reactor batch function takes (batch, context)"
    })
  end

  def validate!(:reducer, module) do
    functions =
      check!(module, %{
        captured: module.__chronicle_reducer__(:batch_functions),
        per_event: module.__chronicle_reducer__(:per_event),
        per_event_callbacks: [reduce: 3],
        batch_arity: 3,
        batch_shape: "a reducer batch function takes (batch, current, context)"
      })

    cond do
      length(functions.batch) > 1 ->
        raise ReducerHasMoreThanOneBatchFunction, observer: module

      functions.batch != [] and functions.per_event != [] ->
        raise ReducerMixesBatchAndPerEventFunctions, observer: module

      true ->
        functions
    end
  end

  defp check!(module, spec) do
    batch = Enum.map(spec.captured, &check_function!(module, spec, &1))
    check_reaches_one_function!(module, batch, spec.per_event)

    %{batch: batch, per_event: spec.per_event}
  end

  defp check_function!(module, spec, {name, arity, kind, observed}) do
    cond do
      {name, arity} in spec.per_event_callbacks ->
        raise ObservesOnlyOnBatchFunctions, observer: module, function: "#{name}/#{arity}"

      kind != :def ->
        raise InvalidBatchFunction,
          observer: module,
          function: "#{name}/#{arity}",
          expected: "it must be public (def), #{spec.batch_shape}"

      arity != spec.batch_arity ->
        raise InvalidBatchFunction,
          observer: module,
          function: "#{name}/#{arity}",
          expected: spec.batch_shape

      true ->
        Enum.each(observed, &check_event_type!(module, name, arity, &1))
        {name, observed}
    end
  end

  defp check_event_type!(module, name, arity, event_type) do
    unless is_atom(event_type) and Code.ensure_loaded?(event_type) and
             function_exported?(event_type, :__chronicle_event_type__, 1) do
      raise BatchFunctionObservesUnknownEventType,
        observer: module,
        function: "#{name}/#{arity}",
        event_type: event_type
    end
  end

  defp check_reaches_one_function!(module, batch, per_event) do
    all = Enum.flat_map(batch, fn {_name, observed} -> observed end) ++ Enum.uniq(per_event)

    case all -- Enum.uniq(all) do
      [] ->
        :ok

      [duplicate | _] ->
        raise EventTypeObservedByMoreThanOneFunction, observer: module, event_type: duplicate
    end
  end
end
