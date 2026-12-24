defmodule PolarExpress.OAuth do
  @moduledoc """
  Polar OAuth2 convenience helpers.

  Delegates to the generated `PolarExpress.Services.Oauth2Service`.

  The token, revoke and introspect endpoints authenticate the OAuth client with
  `client_id` and `client_secret`, sent as a form-encoded body. The API key of
  the `PolarExpress.Client` is not sent to them.

  ## Usage

      client = PolarExpress.client(System.fetch_env!("POLAR_ACCESS_TOKEN"))

      # Exchange an authorization code for a token
      {:ok, token} =
        PolarExpress.OAuth.token(client, %{
          grant_type: "authorization_code",
          client_id: client_id,
          client_secret: client_secret,
          code: code,
          redirect_uri: "https://example.com/oauth/callback"
        })

      # Refresh it
      {:ok, token} =
        PolarExpress.OAuth.token(client, %{
          grant_type: "refresh_token",
          client_id: client_id,
          client_secret: client_secret,
          refresh_token: token.refresh_token
        })

      # Introspect a token
      {:ok, info} =
        PolarExpress.OAuth.introspect(client, %{
          token: token.access_token,
          client_id: client_id,
          client_secret: client_secret
        })

      # Revoke a token
      {:ok, _} =
        PolarExpress.OAuth.revoke(client, %{
          token: token.access_token,
          client_id: client_id,
          client_secret: client_secret
        })
  """

  defdelegate token(client, params \\ %{}, opts \\ []),
    to: PolarExpress.Services.Oauth2Service,
    as: :request_token

  defdelegate revoke(client, params \\ %{}, opts \\ []),
    to: PolarExpress.Services.Oauth2Service,
    as: :revoke_token

  defdelegate introspect(client, params \\ %{}, opts \\ []),
    to: PolarExpress.Services.Oauth2Service,
    as: :introspect_token
end
