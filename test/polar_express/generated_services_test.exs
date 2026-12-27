defmodule PolarExpress.GeneratedServicesTest do
  @moduledoc """
  Request and response behaviour that the generator derives from the OpenAPI
  spec, observed through the generated services.
  """
  use ExUnit.Case, async: true

  alias PolarExpress.Schemas.AuthorizeOrganization
  alias PolarExpress.Schemas.AuthorizeResponseOrganization
  alias PolarExpress.Schemas.CustomerOrder
  alias PolarExpress.Schemas.PaymentRecoveryOrder
  alias PolarExpress.Schemas.UserInfoUser
  alias PolarExpress.Services.CustomerPortal
  alias PolarExpress.Services.CustomersService
  alias PolarExpress.Services.Oauth2Service

  setup do
    %{client: PolarExpress.client("pk_test_junk", server: :sandbox)}
  end

  describe "OAuth client credential operations" do
    for operation <- [:request_token, :revoke_token, :introspect_token] do
      test "#{operation} sends a form body and no Authorization header", %{client: client} do
        PolarExpress.Test.stub(fn %{headers: headers, body: body} ->
          assert {"content-type", "application/x-www-form-urlencoded"} in headers
          refute List.keymember?(headers, "authorization", 0)
          assert URI.decode_query(body) == %{"client_id" => "id", "client_secret" => "s&cret"}
          {200, [], "{}"}
        end)

        params = %{client_id: "id", client_secret: "s&cret"}
        assert {:ok, _} = apply(Oauth2Service, unquote(operation), [client, params])
      end
    end
  end

  describe "inline union responses" do
    test "authorize keeps the organization's data", %{client: client} do
      PolarExpress.Test.stub(fn _ ->
        {200, [],
         JSON.encode!(%{
           sub_type: "organization",
           sub: %{id: "org_1", slug: "acme", name: "Acme"}
         })}
      end)

      assert {:ok, %AuthorizeResponseOrganization{sub: sub}} = Oauth2Service.authorize(client)
      assert %AuthorizeOrganization{slug: "acme", name: "Acme"} = sub
    end

    test "a portal order is a full order or, for a recovery token, its payment details", %{
      client: client
    } do
      PolarExpress.Test.stub(fn _ ->
        {200, [], ~s({"id":"o_1","status":"pending","currency":"usd","is_payment_required":true})}
      end)

      assert {:ok, %CustomerOrder{id: "o_1"}} =
               CustomerPortal.OrdersService.get_order(client, "o_1")

      PolarExpress.Test.stub(fn _ ->
        {200, [],
         ~s({"type":"payment_recovery_order","due_amount":500,"currency":"usd","status":"pending","payment_processor_metadata":{}})}
      end)

      assert {:ok, %PaymentRecoveryOrder{due_amount: 500}} =
               CustomerPortal.OrdersService.get_order(client, "o_1")
    end

    test "userinfo returns the variant that holds every field", %{client: client} do
      PolarExpress.Test.stub(fn _ -> {200, [], ~s({"sub":"org_1","name":"Acme"})} end)

      assert {:ok, %UserInfoUser{sub: "org_1", name: "Acme"}} =
               Oauth2Service.get_user_info(client)
    end
  end

  describe "path parameters" do
    test "are sent as one literal path segment", %{client: client} do
      PolarExpress.Test.stub(fn %{url: url} ->
        assert url ==
                 "https://sandbox-api.polar.sh/v1/customers/external/a%2Fb%3Fpart%3D2%23%25"

        {200, [], "{}"}
      end)

      assert {:ok, _} = CustomersService.get_customer_by_external_id(client, "a/b?part=2#%")
    end

    test "reject dot segments before any request is made", %{client: client} do
      PolarExpress.Test.stub(fn _ -> flunk("no request expected") end)

      assert_raise ArgumentError, fn -> CustomersService.get_customer(client, "..") end
    end
  end
end
