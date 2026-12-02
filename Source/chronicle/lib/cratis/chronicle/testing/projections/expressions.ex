# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Testing.Projections.Expressions do
  @moduledoc false

  # The values of a projection mapping, as `Cratis.Chronicle.Testing.Projections` evaluates them in
  # memory: the same ones the kernel evaluates (see `Cratis.Chronicle.Registration.Coordinator`,
  # which turns them into the kernel's expression strings), taken from the event, the event
  # source id and the event context.

  alias Cratis.Chronicle.Testing.UnsupportedProjectionOperation

  defstruct [:event, :event_source_id, :context, :read_model]

  @type t :: %__MODULE__{}

  @doc "The value `expression` has for the event of `env`."
  @spec resolve(term(), t()) :: term()
  def resolve(:event_source_id, env), do: env.event_source_id
  def resolve(:occurred, env), do: context_value(env, "Occurred", ":occurred")

  def resolve({:caused_by, property}, env) when property in [:subject, :name, :user_name] do
    case context_value(env, "CausedBy", inspect({:caused_by, property})) do
      nil -> nil
      identity -> Map.get(identity, property)
    end
  end

  def resolve({:event_context, path}, env),
    do: context_value(env, path_text(path), inspect({:event_context, path}))

  def resolve({:value, value}, _env), do: value
  def resolve(value, _env) when is_boolean(value) or is_number(value), do: value
  def resolve(atom, env) when is_atom(atom), do: Map.get(env.event, atom)
  def resolve(expression, env) when is_binary(expression), do: parse(expression, env)

  defp parse("$null", _env), do: nil
  defp parse("$eventSourceId", env), do: env.event_source_id
  defp parse("$value(" <> rest = expression, _env), do: constant(rest, expression)

  defp parse("$eventContext(" <> rest = expression, env),
    do: context_value(env, bracketed(rest, expression), expression)

  defp parse("$causedBy(" <> rest = expression, env) do
    property = rest |> bracketed(expression) |> Macro.underscore() |> String.to_atom()
    resolve({:caused_by, property}, env)
  end

  # Anything else names an event property, sent camelCase.
  defp parse(property, env) do
    property
    |> String.split(".")
    |> Enum.map(&(&1 |> Macro.underscore() |> String.to_atom()))
    |> Enum.reduce(env.event, fn segment, value -> value && Map.get(value, segment) end)
  end

  defp constant(rest, expression), do: bracketed(rest, expression)

  defp bracketed(rest, expression) do
    if String.ends_with?(rest, ")"),
      do: String.slice(rest, 0..-2//1),
      else: raise(ArgumentError, "#{inspect(expression)} is not a projection expression")
  end

  defp path_text(path) when is_atom(path),
    do: path |> Atom.to_string() |> String.split("_") |> Enum.map_join(&String.capitalize/1)

  defp path_text(path), do: path

  # A property of the event context, by its PascalCase path (`Occurred`, `EventType.Id`).
  defp context_value(%__MODULE__{context: nil, read_model: read_model}, _path, what) do
    raise UnsupportedProjectionOperation,
      read_model: read_model,
      operation: "#{what} (pass the event context to Projections.apply_event/5)"
  end

  defp context_value(%__MODULE__{context: context}, path, _what) do
    path
    |> String.split(".")
    |> Enum.reduce(context, fn segment, value -> value && fetch(value, segment) end)
  end

  defp fetch(value, segment) do
    key = segment |> Macro.underscore() |> String.to_atom()

    case value do
      %{} -> Map.get(value, key)
      _ -> nil
    end
  end

  @doc """
  Converts `value` to the schema type of the field it is set on, the way the kernel does: text
  into a date or time, a number, a boolean or an enum member. A value that does not convert, or a
  field of no known type, keeps the value.
  """
  @spec coerce(term(), term()) :: term()
  def coerce(value, :datetime) when is_binary(value) do
    case DateTime.from_iso8601(value) do
      {:ok, at, _offset} -> at
      _ -> value
    end
  end

  def coerce(value, :naive_datetime) when is_binary(value) do
    case NaiveDateTime.from_iso8601(value) do
      {:ok, at} -> at
      _ -> value
    end
  end

  def coerce(value, :date) when is_binary(value) do
    case Date.from_iso8601(value) do
      {:ok, date} -> date
      _ -> value
    end
  end

  def coerce(value, :time) when is_binary(value) do
    case Time.from_iso8601(value) do
      {:ok, time} -> time
      _ -> value
    end
  end

  def coerce(value, :integer) when is_binary(value) do
    case Integer.parse(value) do
      {number, ""} -> number
      _ -> value
    end
  end

  def coerce(value, :float) when is_binary(value) do
    case Float.parse(value) do
      {number, ""} -> number
      _ -> value
    end
  end

  def coerce("true", :boolean), do: true
  def coerce("false", :boolean), do: false

  def coerce(value, {:enum, members}) when is_binary(value) do
    Enum.find(members, value, &(Atom.to_string(&1) == value))
  end

  def coerce(value, _type), do: value
end
