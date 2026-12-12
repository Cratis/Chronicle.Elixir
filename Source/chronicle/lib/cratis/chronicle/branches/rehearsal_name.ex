# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Branches.RehearsalName do
  @moduledoc """
  The rules for the name of a rehearsal: a stage inside the production deployment with its own
  isolated data.

  Its absence means production, so `Production` is never a rehearsal name, and neither is `Main`.
  A name starts with a letter and holds at most 32 letters, digits and dashes. Names are compared
  ignoring case, and the kernel addresses a rehearsal by its lowercased name.

      iex> Cratis.Chronicle.Branches.RehearsalName.valid?("Staging")
      true

      iex> Cratis.Chronicle.Branches.RehearsalName.valid?("production")
      false
  """

  alias Cratis.Chronicle.Branches.InvalidRehearsalName

  @pattern ~r/\A[A-Za-z][A-Za-z0-9-]{0,31}\z/
  @reserved_names ["Production", "Main"]

  @doc "The pattern every rehearsal name must match, as a string."
  @spec pattern() :: String.t()
  def pattern, do: "^[A-Za-z][A-Za-z0-9-]{0,31}$"

  @doc "The names no rehearsal can have, regardless of case."
  @spec reserved_names() :: [String.t()]
  def reserved_names, do: @reserved_names

  @doc """
  Checks whether a value is a valid rehearsal name.
  """
  @spec valid?(term()) :: boolean()
  def valid?(value) when is_binary(value) do
    Regex.match?(@pattern, value) and
      not Enum.any?(@reserved_names, &(String.downcase(&1) == String.downcase(value)))
  end

  def valid?(_), do: false

  @doc """
  Returns `{:ok, name}` for a valid rehearsal name, or `{:error, %InvalidRehearsalName{}}`.
  """
  @spec validate(term()) :: {:ok, String.t()} | {:error, InvalidRehearsalName.t()}
  def validate(value) do
    if valid?(value),
      do: {:ok, value},
      else: {:error, %InvalidRehearsalName{name: value}}
  end
end
