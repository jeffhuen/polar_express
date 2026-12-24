defmodule PolarExpress.OAuthTest do
  use ExUnit.Case, async: true

  alias PolarExpress.OAuth

  @credentials %{client_id: "polar_ci_123", client_secret: "polar_cs_456"}

  # The OAuth endpoints take a form body and authenticate the OAuth client from
  # it, so the API key must not be sent.
  defp stub_form(path, response) do
    test_pid = self()

    PolarExpress.Test.stub(fn %{method: :post, url: url, headers: headers, body: body} ->
      assert url == "https://api.polar.sh" <> path

      assert List.keyfind(headers, "content-type", 0) ==
               {"content-type", "application/x-www-form-urlencoded"}

      refute List.keyfind(headers, "authorization", 0)

      send(test_pid, {:form, URI.decode_query(body)})
      {200, [], response}
    end)
  end

  describe "token/3" do
    test "exchanges an authorization code" do
      stub_form("/v1/oauth2/token", ~s({"access_token": "polar_at_xxx", "token_type": "Bearer"}))

      client = PolarExpress.client("pk_test_123")

      params =
        Map.merge(@credentials, %{
          grant_type: "authorization_code",
          code: "test_code",
          redirect_uri: "https://example.com/callback?a=1&b=2"
        })

      assert {:ok, %PolarExpress.Schemas.TokenResponse{access_token: "polar_at_xxx"}} =
               OAuth.token(client, params)

      assert_received {:form, form}

      assert form == %{
               "client_id" => "polar_ci_123",
               "client_secret" => "polar_cs_456",
               "grant_type" => "authorization_code",
               "code" => "test_code",
               "redirect_uri" => "https://example.com/callback?a=1&b=2"
             }
    end
  end

  describe "revoke/3" do
    test "sends the token and client credentials" do
      stub_form("/v1/oauth2/revoke", ~s({}))

      client = PolarExpress.client("pk_test_123")

      assert {:ok, _} = OAuth.revoke(client, Map.put(@credentials, :token, "polar_at_xxx"))
      assert_received {:form, %{"token" => "polar_at_xxx", "client_id" => "polar_ci_123"}}
    end
  end

  describe "introspect/3" do
    test "sends the token and client credentials" do
      stub_form("/v1/oauth2/introspect", ~s({"active": true, "scope": "openid"}))

      client = PolarExpress.client("pk_test_123")

      assert {:ok, %PolarExpress.Schemas.IntrospectTokenResponse{active: true}} =
               OAuth.introspect(client, Map.put(@credentials, :token, "polar_at_xxx"))

      assert_received {:form, %{"token" => "polar_at_xxx", "client_secret" => "polar_cs_456"}}
    end
  end
end
