# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule ConsoleSample.ReadModels.Customer do
  @moduledoc "Customer read model used for the compliance and PII demonstration."

  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :full_name, :string, pii: "Customer full name"
    field :email, :string, pii: "Customer email address"
    field :phone_number, :string, pii: "Customer phone number"
    field :street_address, :string, pii: "Customer street address"
    field :city, :string, pii: "Customer city"
    field :postal_code, :string, pii: "Customer postal code"
    field :country, :string
    field :customer_number, :string
    field :account_status, :string, default: "active"
    field :total_orders, :integer
  end
end
