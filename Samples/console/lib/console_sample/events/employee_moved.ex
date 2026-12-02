# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule ConsoleSample.Events.EmployeeMoved do
  @moduledoc "An employee has relocated to a new address."

  use Cratis.Chronicle.Events.EventType, id: "employee-moved"

  schema do
    field :address, :string
    field :city, :string
    field :zip_code, :string
    field :country, :string
  end
end
