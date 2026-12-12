# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Branches.BranchReference do
  @moduledoc """
  A reference to a branch: its name and the identifier the application supplied.

  It is what `Cratis.Chronicle.Events.EventContext` carries in `:branch` for an event appended in
  a branch.
  """

  @type t :: %__MODULE__{name: String.t(), id: String.t()}

  defstruct name: "", id: ""
end
