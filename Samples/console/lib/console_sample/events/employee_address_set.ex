# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule ConsoleSample.Events.EmployeeAddressSet do
  @moduledoc "An employee's address has been set."

  use Cratis.Chronicle.Events.EventType, id: "employee-address-set"

  schema do
    field :address, :string
    field :city, :string
    field :zip_code, :string
    field :country, :string
  end
end
