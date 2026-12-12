# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Branches.InvalidBranchLease do
  @moduledoc """
  A branch lease whose duration or grace period is not a positive length of time.
  """

  @type t :: %__MODULE__{duration: term(), grace_period: term()}

  defexception [:duration, :grace_period]

  @impl true
  def message(%__MODULE__{duration: duration, grace_period: grace_period}) do
    "A branch lease needs a positive duration and grace period; got #{inspect(duration)} and " <>
      "#{inspect(grace_period)}."
  end
end
