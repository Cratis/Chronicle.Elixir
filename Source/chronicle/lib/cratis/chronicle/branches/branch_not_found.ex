# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Branches.BranchNotFound do
  @moduledoc """
  A branch the kernel just changed could not be read back.
  """

  @type t :: %__MODULE__{name: String.t(), id: String.t()}

  defexception [:name, :id]

  @impl true
  def message(%__MODULE__{name: name, id: id}),
    do: "There is no branch named '#{name}' with id '#{id}'."
end
