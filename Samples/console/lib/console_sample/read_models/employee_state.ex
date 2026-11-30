# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule ConsoleSample.ReadModels.EmployeeState do
  @moduledoc "Employee read model produced by the reducer-backed sample."

  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :first_name, :string
    field :last_name, :string
    field :title, :string
    field :email, :string
    field :address, :string
    field :city, :string
    field :zip_code, :string
    field :country, :string
  end
end
