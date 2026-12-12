# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Branches.InvalidRehearsalName do
  @moduledoc """
  A rehearsal name that does not follow the rules in `Cratis.Chronicle.Branches.RehearsalName`.
  """

  @type t :: %__MODULE__{name: term()}

  defexception [:name]

  @impl true
  def message(%__MODULE__{name: name}) do
    "'#{name}' is not a valid rehearsal name. It must start with a letter, hold at most 32 " <>
      "letters, digits and '-', and cannot be 'Production' or 'Main'."
  end
end
