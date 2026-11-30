# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule ConsoleSample.Events.CustomerRegistered do
  @moduledoc "Registers a customer whose data contains personally identifiable information."

  use Cratis.Chronicle.Events.EventType, id: "customer-registered"

  schema do
    field :customer_id, :string
    field :email, :string, pii: "Customer email address"
    field :full_name, :string, pii: "Customer full name"
    field :phone_number, :string, pii: "Customer phone number"
  end

  unique_event_type()
end
