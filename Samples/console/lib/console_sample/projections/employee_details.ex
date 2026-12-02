# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule ConsoleSample.Projections.EmployeeDetails do
  @moduledoc """
  Model-bound projection — the projection definition lives directly inside the read model
  via `from` macros. The projection engine auto-maps properties with matching names; only
  `EmployeePromoted` needs an explicit mapping because the event field is `new_title`.
  """

  use Cratis.Chronicle.ReadModels.ReadModel

  alias ConsoleSample.Events.{
    EmployeeAddressSet,
    EmployeeHired,
    EmployeeMoved,
    EmployeePromoted
  }

  schema do
    field :id, :string
    field :first_name, :string
    field :last_name, :string
    field :title, :string
    field :address, :string
    field :city, :string
    field :zip_code, :string
    field :country, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(EmployeeHired)
    |> from(EmployeePromoted, set: [title: :new_title])
    |> from(EmployeeAddressSet)
    |> from(EmployeeMoved)
  end
end
