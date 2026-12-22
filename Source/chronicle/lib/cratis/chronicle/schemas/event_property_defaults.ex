# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Schemas.EventPropertyDefaults do
  @moduledoc false

  alias Cratis.Chronicle.Serialization

  @spec collect(module()) :: %{String.t() => String.t()}
  def collect(module), do: collect_type(module, "", %{})

  defp collect_type({:list, type}, path, defaults),
    do: collect_type(type, path <> "/items", defaults)

  defp collect_type({:map, type}, path, defaults),
    do: collect_type(type, path <> "/additionalProperties", defaults)

  defp collect_type(module, path, defaults) when is_atom(module) do
    if Code.ensure_loaded?(module) and function_exported?(module, :__chronicle_schema__, 0) do
      Enum.reduce(module.__chronicle_schema__(), defaults, fn field, acc ->
        pointer = path <> "/properties/" <> escape(Serialization.wire_key(field.name, :camel))
        collect_type(field.type, pointer, put_default(field, pointer, acc))
      end)
    else
      defaults
    end
  end

  defp collect_type(_type, _path, defaults), do: defaults

  # As in the .NET client, send the proposal even for protected fields so the kernel can
  # reject adding a protected property with a default rather than silently dropping it.
  defp put_default(%{declared_default?: true, default: value}, pointer, defaults)
       when not is_nil(value),
       do: put_encoded(value, pointer, defaults)

  defp put_default(_field, _pointer, defaults), do: defaults

  # A default that is always overridden never needed a JSON form, so it must not stop
  # registration. Without a proposal the kernel refuses the field only if it is newly added.
  defp put_encoded(value, pointer, defaults) do
    Map.put(defaults, pointer, Serialization.to_json(value))
  rescue
    _error in [Protocol.UndefinedError, Jason.EncodeError] -> defaults
  end

  defp escape(token), do: token |> String.replace("~", "~0") |> String.replace("/", "~1")
end
