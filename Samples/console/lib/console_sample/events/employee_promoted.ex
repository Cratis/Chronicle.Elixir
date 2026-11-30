# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule ConsoleSample.Events.EmployeePromoted do
  @moduledoc "An employee has been promoted to a new title."

  use Cratis.Chronicle.Events.EventType, id: "employee-promoted"

  schema do
    field :new_title, :string
  end
end
