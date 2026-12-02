# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule ConsoleSample.Events.EmployeeHired do
  @moduledoc "An employee has been hired into the organization."

  use Cratis.Chronicle.Events.EventType, id: "employee-hired"

  schema do
    field :first_name, :string
    field :last_name, :string
    field :title, :string
  end

  unique_event_type()
end
