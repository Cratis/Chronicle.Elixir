# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Schemas.EventPropertyDefaults do
  @moduledoc false

  alias Cratis.Chronicle.Serialization

  defmodule InvalidDefault do
    @moduledoc false
    defexception [:message]
  end

  @spec collect(module()) :: %{String.t() => String.t()}
  def collect(module), do: collect_type(module, "", %{}, module)

  defp collect_type({:list, type}, path, defaults, event),
    do: collect_type(type, path <> "/items", defaults, event)

  defp collect_type({:map, type}, path, defaults, event),
    do: collect_type(type, path <> "/additionalProperties", defaults, event)

  defp collect_type(module, path, defaults, event) when is_atom(module) do
    if Code.ensure_loaded?(module) and function_exported?(module, :__chronicle_schema__, 0) do
      Enum.reduce(module.__chronicle_schema__(), defaults, fn field, acc ->
        pointer = property_pointer(path, field.name)
        collect_type(field.type, pointer, put_default(field, pointer, acc, event), event)
      end)
    else
      defaults
    end
  end

  defp collect_type(_type, _path, defaults, _event), do: defaults

  # As in the .NET client, send the proposal even for protected fields so the kernel can
  # reject adding a protected property with a default rather than silently dropping it.
  defp put_default(
         %{declared_default?: true, default: value, type: type},
         pointer,
         defaults,
         event
       )
       when not is_nil(value) do
    validate!(type, value, pointer, event)
    Map.put(defaults, pointer, encode!(type, value, pointer, event))
  end

  defp put_default(_field, _pointer, defaults, _event), do: defaults

  # Match DSL types, not just JSON kinds (enums, concepts and dates serialize as scalars).
  defp validate!(type, %{__struct__: Decimal}, path, event) do
    raise InvalidDefault,
      message:
        "#{inspect(event)} default at #{path}: expected #{inspect(type)}. " <>
          "Decimal defaults are not supported; use a number for :float or a decimal string for :string."
  end

  defp validate!(type, value, path, event) when type in [:string, :uuid] and is_binary(value) do
    unless String.valid?(value), do: invalid!(type, path, event)
  end

  defp validate!(:integer, value, _, _) when is_integer(value), do: :ok
  defp validate!(:float, value, _, _) when is_number(value), do: :ok
  defp validate!(:boolean, value, _, _) when is_boolean(value), do: :ok
  defp validate!(:datetime, %DateTime{}, _, _), do: :ok
  defp validate!(:naive_datetime, %NaiveDateTime{}, _, _), do: :ok
  defp validate!(:date, %Date{}, _, _), do: :ok
  defp validate!(:time, %Time{}, _, _), do: :ok

  defp validate!({:enum, values} = type, value, path, event) do
    unless value in values, do: invalid!(type, path, event)
  end

  defp validate!({:list, type}, values, path, event) when is_list(values),
    do: Enum.each(values, &validate!(type, &1, path <> "/items", event))

  defp validate!({:map, type}, values, path, event) when is_map(values) and not is_struct(values),
    do:
      Enum.each(Map.values(values), &validate!(type, &1, path <> "/additionalProperties", event))

  defp validate!(:map, values, path, event) when is_map(values) and not is_struct(values),
    do: validate!({:map, nil}, values, path, event)

  defp validate!(module, %module{} = value, path, event) do
    if function_exported?(module, :__chronicle_concept__, 1) do
      validate!(module.__chronicle_concept__(:type), value.value, path, event)
    else
      field_types = Serialization.field_types(module)
      defaults = module.__struct__()

      Enum.each(Map.from_struct(value), fn {name, member} ->
        unless is_nil(member) and is_nil(Map.get(defaults, name)) do
          validate!(Map.get(field_types, name), member, property_pointer(path, name), event)
        end
      end)
    end
  end

  defp validate!(nil, value, path, event) when is_list(value),
    do: validate!({:list, nil}, value, path, event)

  defp validate!(nil, %module{} = value, path, event), do: validate!(module, value, path, event)

  defp validate!(nil, value, path, event) when is_map(value),
    do: validate!(:map, value, path, event)

  defp validate!(nil, _value, _path, _event), do: :ok
  defp validate!(type, _value, path, event), do: invalid!(type, path, event)

  defp invalid!(type, path, event) do
    raise InvalidDefault,
      message: "#{inspect(event)} default at #{path}: expected #{inspect(type)}."
  end

  defp property_pointer(path, name),
    do: path <> "/properties/" <> escape(Serialization.wire_key(name, :camel))

  defp encode!(type, value, pointer, event) do
    Serialization.to_json(value)
  rescue
    _error in [Protocol.UndefinedError, Jason.EncodeError] -> invalid!(type, pointer, event)
  end

  defp escape(token), do: token |> String.replace("~", "~0") |> String.replace("/", "~1")
end
