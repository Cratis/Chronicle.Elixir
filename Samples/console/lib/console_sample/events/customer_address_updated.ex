# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule ConsoleSample.Events.CustomerAddressUpdated do
  @moduledoc "Updates a customer's address."

  use Cratis.Chronicle.Events.EventType, id: "customer-address-updated"

  schema do
    field :customer_id, :string
    field :street_address, :string, pii: "Customer street address"
    field :city, :string, pii: "Customer city"
    field :postal_code, :string, pii: "Customer postal code"
    field :country, :string
  end
end
