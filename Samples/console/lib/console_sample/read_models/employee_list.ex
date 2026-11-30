# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule ConsoleSample.ReadModels.EmployeeList do
  @moduledoc "Employee list read model — pure data structure populated by the declarative `EmployeeListProjection`."

  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :first_name, :string
    field :last_name, :string
    field :title, :string
  end
end
