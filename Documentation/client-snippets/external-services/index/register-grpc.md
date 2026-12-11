```elixir
defmodule MyApp.ExternalServicesIndexRegisterGrpc do
  def register_spectrum(token) do
    Cratis.Chronicle.ExternalServices.register("Spectrum", fn builder ->
      builder
      |> Cratis.Chronicle.ExternalServices.DefinitionBuilder.grpc("https://spectrum.example.com")
      |> Cratis.Chronicle.ExternalServices.DefinitionBuilder.with_bearer_token(token)
    end)
  end
end
```
