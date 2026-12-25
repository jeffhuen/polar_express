# Stands in for a generated params struct, whose fields follow the OpenAPI spec.
defmodule PolarExpress.Params.ClientTestParams do
  defstruct [:name, :description, :starts_at, :address, :tags, :metadata]
end

defmodule PolarExpress.ClientTest do
  use ExUnit.Case, async: true

  alias PolarExpress.Client
  alias PolarExpress.Params.ClientTestParams
  alias PolarExpress.Services.CustomersService
  alias PolarExpress.Services.OrdersService
  alias PolarExpress.Services.OrganizationDomainsService
  alias PolarExpress.Test.Fixtures, as: F

  describe "client/0" do
    setup do
      on_exit(fn ->
        Application.delete_env(:polar_express, :api_key)
        Application.delete_env(:polar_express, :max_retries)
        Application.delete_env(:polar_express, :server)
        Application.delete_env(:polar_express, :webhook_secret)
      end)

      :ok
    end

    test "does not read application config" do
      Application.put_env(:polar_express, :api_key, "pk_test_from_config")

      assert_raise ArgumentError, ~r/pass an API key explicitly/, fn ->
        PolarExpress.client()
      end
    end
  end

  describe "client/1 (keyword opts)" do
    setup do
      on_exit(fn ->
        Application.delete_env(:polar_express, :api_key)
        Application.delete_env(:polar_express, :max_retries)
      end)

      :ok
    end

    test "uses only explicit keyword opts" do
      Application.put_env(:polar_express, :max_retries, 5)

      client = PolarExpress.client(api_key: "pk_test_kwarg")
      assert client.api_key == "pk_test_kwarg"
      assert client.max_retries == 2
    end

    test "raises when keyword opts do not include api_key" do
      assert_raise ArgumentError, ~r/pass an API key explicitly/, fn ->
        PolarExpress.client(max_retries: 10)
      end
    end
  end

  describe "client/2 (explicit key + opts)" do
    setup do
      on_exit(fn ->
        Application.delete_env(:polar_express, :api_key)
        Application.delete_env(:polar_express, :max_retries)
      end)

      :ok
    end

    test "does not merge application config defaults" do
      Application.put_env(:polar_express, :api_key, "pk_test_cfg")
      Application.put_env(:polar_express, :max_retries, 5)

      client = PolarExpress.client("pk_test_explicit")
      assert client.api_key == "pk_test_explicit"
      assert client.max_retries == 2
    end

    test "uses explicit opts" do
      client = PolarExpress.client("pk_test_key", max_retries: 10)
      assert client.max_retries == 10
    end
  end

  describe "struct defaults" do
    test "has correct default values" do
      client = %Client{api_key: "pk_test"}
      assert client.base_url == "https://api.polar.sh"
      assert client.server == :production
      assert client.max_retries == 2
      assert client.timeout_ms == 30_000
      assert client.finch == PolarExpress.Finch
    end
  end

  describe "request/4 with stubs" do
    test "successful GET request" do
      PolarExpress.Test.stub(fn %{method: :get, url: url} ->
        assert url =~ "/v1/organizations/org_123"
        {200, [], ~s({"id": "org_123", "name": "My Org"})}
      end)

      client = PolarExpress.client("pk_test_123")
      {:ok, data} = Client.request(client, :get, "/v1/organizations/org_123")

      assert data["id"] == "org_123"
      assert data["name"] == "My Org"
    end

    test "successful POST with JSON params" do
      PolarExpress.Test.stub(fn %{method: :post, body: body, headers: headers} ->
        assert List.keyfind(headers, "content-type", 0) ==
                 {"content-type", "application/json"}

        decoded = JSON.decode!(body)
        assert decoded["email"] == "jane@example.com"
        assert decoded["name"] == "Jane"

        {200, [], ~s({"id": "cust_new", "email": "jane@example.com"})}
      end)

      client = PolarExpress.client("pk_test_123")

      {:ok, data} =
        Client.request(client, :post, "/v1/customers/",
          params: %{email: "jane@example.com", name: "Jane"}
        )

      assert data["id"] == "cust_new"
    end

    test "GET request with query params" do
      PolarExpress.Test.stub(fn %{method: :get, url: url} ->
        assert url =~ "page=1"
        assert url =~ "limit=10"
        {200, [], ~s({"items": [], "pagination": {"total_count": 0, "max_page": 1}})}
      end)

      client = PolarExpress.client("pk_test_123")

      {:ok, _data} =
        Client.request(client, :get, "/v1/orders/", params: %{page: 1, limit: 10})
    end

    test "POST without params sends no body" do
      PolarExpress.Test.stub(fn %{method: :post, body: body, headers: headers} ->
        # No content-type header when there's no body
        assert body == nil
        assert List.keyfind(headers, "content-type", 0) == nil
        {200, [], ~s({"id": "sess_123"})}
      end)

      client = PolarExpress.client("pk_test_123")
      {:ok, data} = Client.request(client, :post, "/v1/customer-sessions/")
      assert data["id"] == "sess_123"
    end

    test "sends authorization header" do
      PolarExpress.Test.stub(fn %{headers: headers} ->
        assert List.keyfind(headers, "authorization", 0) ==
                 {"authorization", "Bearer pk_test_secret"}

        {200, [], ~s({"ok": true})}
      end)

      client = PolarExpress.client("pk_test_secret")
      assert {:ok, _} = Client.request(client, :get, "/v1/organizations/")
    end

    test "sends accept and user-agent headers" do
      PolarExpress.Test.stub(fn %{headers: headers} ->
        assert List.keyfind(headers, "accept", 0) == {"accept", "application/json"}

        {_, ua} = List.keyfind(headers, "user-agent", 0)
        assert ua =~ "polar-express/elixir"

        {200, [], ~s({"ok": true})}
      end)

      client = PolarExpress.client("pk_test_123")
      assert {:ok, _} = Client.request(client, :get, "/v1/organizations/")
    end

    test "returns error for 404 response" do
      PolarExpress.Test.stub(fn _req ->
        body =
          JSON.encode!(%{
            "type" => "ResourceNotFound",
            "detail" => "Organization not found."
          })

        {404, [{"rndr-id", "req_abc"}], body}
      end)

      client = PolarExpress.client("pk_test_123")
      {:error, error} = Client.request(client, :get, "/v1/organizations/org_bad")

      assert error.type == :not_found_error
      assert error.message == "Organization not found."
      assert error.detail == "Organization not found."
      assert error.error_code == "ResourceNotFound"
      assert error.request_id == "req_abc"
      assert error.http_status == 404
    end

    test "returns error for 422 validation error" do
      PolarExpress.Test.stub(fn _req ->
        body =
          JSON.encode!(%{
            "type" => "HttpValidationError",
            "detail" => "Invalid parameters provided."
          })

        {422, [{"rndr-id", "req_val"}], body}
      end)

      client = PolarExpress.client("pk_test_123")
      {:error, error} = Client.request(client, :post, "/v1/products/", params: %{})

      assert error.type == :validation_error
      assert error.message == "Invalid parameters provided."
      assert error.http_status == 422
    end

    test "returns error for 401 authentication error" do
      PolarExpress.Test.stub(fn _req ->
        body = JSON.encode!(%{"detail" => "Invalid API key."})
        {401, [], body}
      end)

      client = PolarExpress.client("pk_bad_key")
      {:error, error} = Client.request(client, :get, "/v1/organizations/")

      assert error.type == :authentication_error
      assert error.message == "Invalid API key."
      assert error.http_status == 401
    end

    test "retries on 500 and eventually succeeds" do
      # Use a counter in the process dictionary to track attempts
      Process.put(:attempt, 0)

      PolarExpress.Test.stub(fn _req ->
        attempt = Process.get(:attempt)
        Process.put(:attempt, attempt + 1)

        if attempt == 0 do
          {500, [], ~s({"detail": "Internal server error"})}
        else
          {200, [], ~s({"id": "org_123"})}
        end
      end)

      client = PolarExpress.client("pk_test_123", max_retries: 2)
      {:ok, data} = Client.request(client, :get, "/v1/organizations/org_123")

      assert data["id"] == "org_123"
      assert Process.get(:attempt) == 2
    end

    test "exhausts retries and returns error" do
      PolarExpress.Test.stub(fn _req ->
        {500, [], ~s({"detail": "Internal server error"})}
      end)

      client = PolarExpress.client("pk_test_123", max_retries: 1)
      {:error, error} = Client.request(client, :get, "/v1/organizations/")

      assert error.type == :api_error
      assert error.http_status == 500
    end

    test "does not retry on 400 client errors" do
      Process.put(:attempt_count, 0)

      PolarExpress.Test.stub(fn _req ->
        count = Process.get(:attempt_count)
        Process.put(:attempt_count, count + 1)
        {400, [], ~s({"detail": "Bad request"})}
      end)

      client = PolarExpress.client("pk_test_123", max_retries: 3)
      {:error, _} = Client.request(client, :get, "/v1/organizations/")

      # Should only be called once — no retries for 400
      assert Process.get(:attempt_count) == 1
    end

    test "retries on 429 rate limit" do
      Process.put(:rate_limit_attempt, 0)

      PolarExpress.Test.stub(fn _req ->
        attempt = Process.get(:rate_limit_attempt)
        Process.put(:rate_limit_attempt, attempt + 1)

        if attempt == 0 do
          {429, [{"retry-after", "1"}], ~s({"detail": "Too many requests"})}
        else
          {200, [], ~s({"id": "org_123"})}
        end
      end)

      client = PolarExpress.client("pk_test_123", max_retries: 2)
      started = System.monotonic_time(:millisecond)
      {:ok, data} = Client.request(client, :get, "/v1/organizations/org_123")

      assert data["id"] == "org_123"
      assert Process.get(:rate_limit_attempt) == 2
      # Retry-After wins over the shorter first backoff (500-750ms).
      assert System.monotonic_time(:millisecond) - started >= 1000
    end

    test "builds full URL from base_url + path" do
      PolarExpress.Test.stub(fn %{url: url} ->
        assert url == "https://api.polar.sh/v1/organizations/"
        {200, [], ~s({"items": [], "pagination": {"total_count": 0, "max_page": 1}})}
      end)

      client = PolarExpress.client("pk_test_123")
      assert {:ok, _} = Client.request(client, :get, "/v1/organizations/")
    end

    test "returns nil for 204 responses" do
      PolarExpress.Test.stub(fn _req ->
        {204, [], ""}
      end)

      client = PolarExpress.client("pk_test_123")
      assert {:ok, nil} = Client.request(client, :delete, "/v1/customers/cus_123")
    end

    test "returns nil for an accepted response without a body" do
      PolarExpress.Test.stub(fn _req -> {202, [], ""} end)

      client = PolarExpress.client("pk_test_123")
      assert {:ok, nil} = Client.request(client, :get, "/v1/orders/ord_1/receipt")
    end

    test "returns an error for a 200 response without a body" do
      PolarExpress.Test.stub(fn _req -> {200, [], ""} end)

      client = PolarExpress.client("pk_test_123")

      assert {:error, %PolarExpress.Error{type: :invalid_response_error}} =
               Client.request(client, :get, "/v1/customers/cus_1")
    end

    test "returns an error for non-JSON 2xx responses" do
      PolarExpress.Test.stub(fn _req ->
        {200, [{"content-type", "text/plain"}], "not json"}
      end)

      client = PolarExpress.client("pk_test_123")
      assert {:error, %PolarExpress.Error{} = error} = Client.request(client, :get, "/v1/raw")
      assert error.type == :invalid_response_error
      assert error.http_status == 200
      assert error.http_body == "not json"
    end
  end

  def forward_exception(_event, _measurements, metadata, test_pid) do
    if self() == test_pid, do: send(test_pid, {:exception, metadata.path})
  end

  describe "params and telemetry edge cases" do
    test "repeated keyword params are all sent, in order" do
      test_pid = self()

      PolarExpress.Test.stub(fn %{url: url} ->
        send(test_pid, {:url, url})
        {200, [], "{}"}
      end)

      client = PolarExpress.client("polar_oat_test")

      PolarExpress.Client.request(client, :get, "/v1/products/",
        params: [sorting: "name", sorting: "-created_at"]
      )

      assert_received {:url, url}
      assert URI.parse(url).query == "sorting=name&sorting=-created_at"
    end

    test "params that cannot be encoded emit an exception event in every request mode" do
      test_pid = self()
      handler = "encoding-#{inspect(test_pid)}"

      :telemetry.attach(
        handler,
        [:polar_express, :request, :exception],
        &__MODULE__.forward_exception/4,
        test_pid
      )

      on_exit(fn -> :telemetry.detach(handler) end)

      client = PolarExpress.client("polar_oat_test")
      opts = [params: %{email: test_pid}]
      fun = fn _chunk, acc -> acc end

      for {path, request} <- [
            {"/request", &PolarExpress.Client.request(client, :get, &1, opts)},
            {"/raw", &PolarExpress.Client.raw_request(client, :get, &1, opts)},
            {"/stream", &PolarExpress.Client.stream_request(client, :get, &1, fun, [], opts)}
          ] do
        assert_raise Protocol.UndefinedError, fn -> request.(path) end
        assert_received {:exception, ^path}
      end
    end
  end

  describe "retry policy" do
    for status <- [408, 429, 500, 502, 503, 504], method <- [:get, :head, :put, :delete] do
      test "#{method} retries #{status}" do
        stub_responses(unquote(status), [{"retry-after", "0"}])

        assert {:error, %PolarExpress.Error{http_status: unquote(status)}} =
                 Client.request(retrying_client(), unquote(method), "/v1/orders/")

        assert attempts() == 3
      end
    end

    test "GET does not retry 409" do
      stub_responses(409, [{"retry-after", "0"}])

      assert {:error, _} = Client.request(retrying_client(), :get, "/v1/orders/")
      assert attempts() == 1
    end

    for method <- [:post, :patch] do
      test "#{method} is not replayed after a server error" do
        stub_responses(503, [{"retry-after", "0"}])

        assert {:error, _} = Client.request(retrying_client(), unquote(method), "/v1/refunds/")
        assert attempts() == 1
      end

      test "#{method} retries a 429 carrying Retry-After" do
        stub_responses(429, [{"retry-after", "0"}])

        assert {:error, _} = Client.request(retrying_client(), unquote(method), "/v1/refunds/")
        assert attempts() == 3
      end
    end

    test "POST does not retry a 429 without Retry-After" do
      stub_responses(429, [])

      assert {:error, _} = Client.request(retrying_client(), :post, "/v1/refunds/")
      assert attempts() == 1
    end

    test "a Retry-After beyond the backoff cap returns the error without retrying" do
      stub_responses(429, [{"retry-after", "61"}])

      assert {:error, %PolarExpress.Error{type: :rate_limit_error, retry_after: 61.0}} =
               Client.request(retrying_client(), :get, "/v1/orders/")

      assert attempts() == 1
    end

    test "only idempotent methods retry connection errors" do
      client = %{retrying_client() | base_url: "http://localhost:1", max_retries: 1}
      attach_telemetry([:stop])

      assert {:error, %PolarExpress.Error{type: :api_connection_error}} =
               Client.request(client, :get, "/v1/orders/")

      assert_receive {:telemetry, :stop, _, %{method: :get, num_retries: 1}}

      assert {:error, %PolarExpress.Error{type: :api_connection_error}} =
               Client.request(client, :post, "/v1/orders/")

      assert_receive {:telemetry, :stop, _, %{method: :post, num_retries: 0}}
    end
  end

  describe "headers" do
    test "the client's :api_version replaces the default, and the request's replaces both" do
      client = PolarExpress.client("pk_test_123", api_version: "2026-10")
      test_pid = self()

      PolarExpress.Test.stub(fn %{headers: headers} ->
        send(test_pid, List.keyfind(headers, "polar-version", 0))
        {200, [], ""}
      end)

      Client.raw_request(client, :get, "/v1/organizations/")
      assert_received {"polar-version", "2026-10"}

      OrdersService.export_orders(client, %{}, api_version: "2026-04")
      assert_received {"polar-version", "2026-04"}
    end

    test "every request mode sends the pinned API version" do
      version = PolarExpress.APIVersion.version()

      PolarExpress.Test.stub(fn %{headers: headers} ->
        assert List.keyfind(headers, "polar-version", 0) == {"polar-version", version}
        {200, [], ~s({})}
      end)

      client = PolarExpress.client("pk_test_123")

      assert {:ok, _} = Client.request(client, :get, "/v1/organizations/")
      assert {:ok, _} = Client.raw_request(client, :get, "/v1/organizations/")
      assert {:ok, _} = stream(client, :get, "/v1/organizations/")
    end

    test "auth: false sends no authorization header" do
      PolarExpress.Test.stub(fn %{headers: headers} ->
        refute List.keyfind(headers, "authorization", 0)
        {200, [], ~s({})}
      end)

      client = PolarExpress.client("pk_test_secret")

      assert {:ok, _} = Client.request(client, :post, "/v1/oauth2/token", auth: false)
      assert {:ok, _} = Client.raw_request(client, :post, "/v1/oauth2/token", auth: false)
      assert {:ok, _} = stream(client, :post, "/v1/oauth2/token", auth: false)
    end
  end

  describe "parameter encoding" do
    @query_params %{
      organization_id: ["a", "b"],
      metadata: %{"tier" => "pro", "seats" => [1, 2], "skip" => nil},
      created_after: ~U[2026-01-02 03:04:05Z],
      is_archived: false,
      offset: 0,
      query: "a b&c",
      missing: nil,
      empty: []
    }

    @query_pairs [
      {"organization_id", "a"},
      {"organization_id", "b"},
      {"metadata[tier]", "pro"},
      {"metadata[seats]", "1"},
      {"metadata[seats]", "2"},
      {"created_after", "2026-01-02T03:04:05Z"},
      {"is_archived", "false"},
      {"offset", "0"},
      {"query", "a b&c"},
      {"missing", ""},
      {"metadata[skip]", ""}
    ]

    for mode <- [:request, :raw_request, :stream_request] do
      test "#{mode} encodes lists, deepObject maps, dates and nils in the query" do
        PolarExpress.Test.stub(fn %{url: url, body: nil} ->
          pairs = url |> URI.parse() |> Map.fetch!(:query) |> URI.query_decoder()
          assert Enum.sort(pairs) == Enum.sort(@query_pairs)
          {200, [], ~s({})}
        end)

        client = PolarExpress.client("pk_test_123")
        assert {:ok, _} = call(unquote(mode), client, :get, "/v1/orders/", params: @query_params)
      end
    end

    test "list order is preserved" do
      PolarExpress.Test.stub(fn %{url: url} ->
        assert URI.parse(url).query == "sorting=name&sorting=-created_at"
        {200, [], ~s({})}
      end)

      client = PolarExpress.client("pk_test_123")

      assert {:ok, _} =
               Client.request(client, :get, "/v1/orders/",
                 params: %{sorting: ["name", "-created_at"]}
               )
    end

    test "params that encode to nothing add no query string" do
      PolarExpress.Test.stub(fn %{url: url} ->
        assert url == "https://api.polar.sh/v1/orders/"
        {200, [], ~s({})}
      end)

      client = PolarExpress.client("pk_test_123")

      assert {:ok, _} =
               Client.request(client, :get, "/v1/orders/", params: %{status: []})
    end

    test "generated structs drop nil fields in the query" do
      PolarExpress.Test.stub(fn %{url: url} ->
        assert URI.parse(url).query == "name=Jane"
        {200, [], ~s({})}
      end)

      client = PolarExpress.client("pk_test_123")

      assert {:ok, _} =
               Client.request(client, :get, "/v1/customers/",
                 params: %ClientTestParams{name: "Jane"}
               )
    end

    test "generated params structs drop unset fields in JSON bodies" do
      PolarExpress.Test.stub(fn %{body: body} ->
        assert JSON.decode!(body) == %{
                 "name" => "Jane",
                 "starts_at" => "2026-01-02T03:04:05Z",
                 "metadata" => %{"cleared" => nil}
               }

        {200, [], ~s({})}
      end)

      client = PolarExpress.client("pk_test_123")

      params = %ClientTestParams{
        name: "Jane",
        starts_at: ~U[2026-01-02 03:04:05Z],
        metadata: %{cleared: nil}
      }

      assert {:ok, _} = Client.request(client, :post, "/v1/customers/", params: params)
    end

    test "plain maps keep explicit nils in JSON bodies" do
      PolarExpress.Test.stub(fn %{body: body} ->
        assert JSON.decode!(body) == %{
                 "name" => nil,
                 "metadata" => %{"a" => nil}
               }

        {200, [], ~s({})}
      end)

      client = PolarExpress.client("pk_test_123")

      params = %{name: nil, metadata: %{a: nil}}

      assert {:ok, _} = Client.request(client, :patch, "/v1/customers/cus_1", params: params)
    end

    test "encoding: :form sends a form body" do
      PolarExpress.Test.stub(fn %{headers: headers, body: body} ->
        assert List.keyfind(headers, "content-type", 0) ==
                 {"content-type", "application/x-www-form-urlencoded"}

        assert body |> URI.query_decoder() |> Enum.sort() ==
                 [{"description", "a b&c"}, {"name", "Jane"}]

        {200, [], ~s({})}
      end)

      client = PolarExpress.client("pk_test_123")
      params = %ClientTestParams{name: "Jane", description: "a b&c"}
      opts = [params: params, encoding: :form]

      for mode <- [:request, :raw_request, :stream_request] do
        assert {:ok, _} = call(mode, client, :post, "/v1/oauth2/token", opts)
      end
    end
  end

  describe "encode_path_param/1" do
    test "escapes everything that could change the path" do
      assert Client.encode_path_param("a/b?c#d e%") == "a%2Fb%3Fc%23d%20e%25"
      assert Client.encode_path_param("cus_1-2.3~4") == "cus_1-2.3~4"
      assert Client.encode_path_param(42) == "42"
    end

    for value <- ["", ".", "..", nil] do
      test "rejects #{inspect(value)}" do
        assert_raise ArgumentError, fn -> Client.encode_path_param(unquote(value)) end
      end
    end
  end

  describe "inspect/1" do
    test "does not reveal the api key" do
      client = PolarExpress.client("pk_test_very_secret")

      refute inspect(client) =~ "very_secret"
      refute inspect(client) =~ "api_key"
      assert inspect(client) =~ "https://api.polar.sh"
    end
  end

  describe "typed responses via resource option" do
    test "GET single resource returns typed struct" do
      PolarExpress.Test.stub(fn %{method: :get, url: url} ->
        assert url =~ "/v1/customers/cust_123"

        body =
          JSON.encode!(%{
            "id" => "cust_123",
            "email" => "alice@example.com",
            "name" => "Alice",
            "email_verified" => true,
            "billing_address" => %{
              "country" => "US",
              "city" => "San Francisco",
              "line1" => "123 Main St"
            },
            "members" => [
              %{"id" => "mem_1", "email" => "alice@example.com", "name" => "Alice"}
            ]
          })

        {200, [], body}
      end)

      client = PolarExpress.client("pk_test_123")

      {:ok, customer} =
        Client.request(client, :get, "/v1/customers/cust_123", resource: F.Customer)

      assert %F.Customer{} = customer
      assert customer.id == "cust_123"
      assert customer.email == "alice@example.com"
      assert customer.email_verified == true

      assert %F.Address{} = customer.billing_address
      assert customer.billing_address.country == "US"
      assert customer.billing_address.city == "San Francisco"

      assert [%F.Member{} = member] = customer.members
      assert member.id == "mem_1"
    end

    test "GET paginated list returns ListObject with typed items" do
      PolarExpress.Test.stub(fn %{method: :get} ->
        body =
          JSON.encode!(%{
            "items" => [
              %{"id" => "sub_1", "status" => "active", "currency" => "usd"},
              %{"id" => "sub_2", "status" => "canceled", "currency" => "eur"}
            ],
            "pagination" => %{"total_count" => 25, "max_page" => 3}
          })

        {200, [], body}
      end)

      client = PolarExpress.client("pk_test_123")

      {:ok, result} =
        Client.request(client, :get, "/v1/subscriptions/",
          resource: PolarExpress.Schemas.Subscription
        )

      assert %PolarExpress.ListObject{} = result
      assert result.pagination.total_count == 25
      assert result.pagination.max_page == 3

      assert [
               %PolarExpress.Schemas.Subscription{} = s1,
               %PolarExpress.Schemas.Subscription{} = s2
             ] = result.items

      assert s1.id == "sub_1"
      assert s1.status == "active"
      assert s2.id == "sub_2"
      assert s2.status == "canceled"
    end

    test "accepts a discriminated union descriptor" do
      PolarExpress.Test.stub(fn _req -> {200, [], ~s({"kind": "address", "country": "US"})} end)

      client = PolarExpress.client("pk_test_123")
      union = {:union, :discriminated, "kind", %{"address" => F.Address}}

      assert {:ok, %F.Address{country: "US"}} =
               Client.request(client, :get, "/v1/things/1", resource: union)
    end

    test "GET lists remember their request for pagination" do
      PolarExpress.Test.stub(fn _req ->
        {200, [], ~s({"items": [], "pagination": {"total_count": 0, "max_page": 1}})}
      end)

      client = PolarExpress.client("pk_test_123")
      opts = [params: %ClientTestParams{name: "Jane"}, resource: F.Customer]

      assert {:ok, %PolarExpress.ListObject{request: request}} =
               Client.request(client, :get, "/v1/customers/", opts)

      assert request.path == "/v1/customers/"
      assert request.opts[:params] == %{name: "Jane"}
      assert request.opts[:resource] == F.Customer

      assert {:ok, %PolarExpress.ListObject{request: nil}} =
               Client.request(client, :post, "/v1/customers/search")
    end

    test "without resource option returns raw map (backward compat)" do
      PolarExpress.Test.stub(fn _req ->
        {200, [], ~s({"id": "cust_123", "email": "alice@example.com"})}
      end)

      client = PolarExpress.client("pk_test_123")
      {:ok, data} = Client.request(client, :get, "/v1/customers/cust_123")

      assert is_map(data)
      refute is_struct(data)
      assert data["id"] == "cust_123"
    end
  end

  describe "telemetry" do
    setup do
      attach_telemetry([:start, :stop, :exception])
    end

    test "emits start and stop events on success" do
      PolarExpress.Test.stub(fn _req ->
        {200, [{"rndr-id", "req_test_123"}], ~s({"id": "org_1"})}
      end)

      client = PolarExpress.client("pk_test_123")
      {:ok, _} = Client.request(client, :get, "/v1/organizations/org_1")

      assert_receive {:telemetry, :start, %{system_time: _},
                      %{method: :get, path: "/v1/organizations/org_1"}}

      assert_receive {:telemetry, :stop, %{duration: duration},
                      %{
                        method: :get,
                        path: "/v1/organizations/org_1",
                        server: :production,
                        http_status: 200,
                        num_retries: 0,
                        request_id: "req_test_123"
                      }}

      assert is_integer(duration) and duration > 0
    end

    test "includes http_status and error on failure" do
      PolarExpress.Test.stub(fn _req ->
        body =
          JSON.encode!(%{"type" => "ResourceNotFound", "detail" => "Not found"})

        {404, [{"rndr-id", "req_fail"}], body}
      end)

      client = PolarExpress.client("pk_test_123")
      {:error, _} = Client.request(client, :get, "/v1/organizations/bad")

      assert_receive {:telemetry, :stop, %{duration: _},
                      %{
                        http_status: 404,
                        num_retries: 0,
                        request_id: "req_fail",
                        error: %PolarExpress.Error{}
                      }}
    end

    test "reports num_retries after retry" do
      Process.put(:telemetry_attempt, 0)

      PolarExpress.Test.stub(fn _req ->
        attempt = Process.get(:telemetry_attempt)
        Process.put(:telemetry_attempt, attempt + 1)

        if attempt == 0 do
          {500, [{"rndr-id", "req_retry_0"}], ~s({"detail": "Server error"})}
        else
          {200, [{"rndr-id", "req_retry_1"}], ~s({"id": "org_ok"})}
        end
      end)

      client = PolarExpress.client("pk_test_123", max_retries: 2)
      {:ok, _} = Client.request(client, :get, "/v1/organizations/")

      assert_receive {:telemetry, :stop, _,
                      %{http_status: 200, num_retries: 1, request_id: "req_retry_1"}}
    end

    test "handles nil request_id when no header present" do
      PolarExpress.Test.stub(fn _req ->
        {200, [], ~s({"id": "org_1"})}
      end)

      client = PolarExpress.client("pk_test_123")
      {:ok, _} = Client.request(client, :get, "/v1/organizations/org_1")

      assert_receive {:telemetry, :stop, _, %{request_id: nil}}
    end

    test "route is the path template, so that IDs do not reach metric tags" do
      PolarExpress.Test.stub(fn _req -> {200, [], ~s({"id": "cus_1"})} end)
      client = PolarExpress.client("pk_test_123")

      {:ok, _} = CustomersService.get_customer_by_external_id(client, "jane@example.com")

      metadata = %{
        path: "/v1/customers/external/jane%40example.com",
        route: "/v1/customers/external/{external_id}"
      }

      assert_receive {:telemetry, :start, _, start}
      assert Map.take(start, [:path, :route]) == metadata
      assert_receive {:telemetry, :stop, _, stop}
      assert Map.take(stop, [:path, :route]) == metadata
    end

    test "route is the path unless a direct call passes :route" do
      PolarExpress.Test.stub(fn _req -> {200, [], "{}"} end)
      client = PolarExpress.client("pk_test_123")

      for mode <- [:request, :raw_request, :stream_request] do
        call(mode, client, :get, "/v1/orders/", [])
        assert_receive {:telemetry, :stop, _, %{route: "/v1/orders/"}}

        call(mode, client, :get, "/v1/orders/o_1", route: "/v1/orders/{id}")
        assert_receive {:telemetry, :stop, _, %{path: "/v1/orders/o_1", route: "/v1/orders/{id}"}}
      end
    end

    test "includes server in telemetry metadata" do
      PolarExpress.Test.stub(fn _req ->
        {200, [], ~s({"ok": true})}
      end)

      client = PolarExpress.client("pk_test_123", server: :sandbox)
      {:ok, _} = Client.request(client, :get, "/v1/organizations/")

      assert_receive {:telemetry, :start, _, %{server: :sandbox}}
      assert_receive {:telemetry, :stop, _, %{server: :sandbox}}
    end
  end

  describe "telemetry for raw and streaming requests" do
    setup do
      attach_telemetry([:start, :stop, :exception])
    end

    test "later pages of a list keep its route" do
      PolarExpress.Test.stub(fn %{url: url} ->
        page = if url =~ "page=2", do: 2, else: 1
        {200, [], ~s({"items":[{"id":"#{page}"}],"pagination":{"total_count":2,"max_page":2}})}
      end)

      client = PolarExpress.client("pk_test_123")
      path = "/v1/organizations/org_1/domains/"
      {:ok, page} = OrganizationDomainsService.list_organization_domains(client, "org_1")
      items = PolarExpress.ListObject.auto_paging_stream(page, client, path)

      assert [%{id: "1"}, %{id: "2"}] = Enum.to_list(items)

      for _ <- 1..2 do
        assert_receive {:telemetry, :stop, _,
                        %{path: ^path, route: "/v1/organizations/{id}/domains/"}}
      end
    end

    test "raw_request emits start and stop events" do
      PolarExpress.Test.stub(fn _req ->
        {422, [{"rndr-id", "req_raw"}], ~s({"detail": "Nope"})}
      end)

      client = PolarExpress.client("pk_test_123")
      {:error, error} = Client.raw_request(client, :get, "/v1/orders/export")

      assert_receive {:telemetry, :start, _,
                      %{method: :get, path: "/v1/orders/export", server: :production}}

      assert_receive {:telemetry, :stop, %{duration: _},
                      %{
                        method: :get,
                        path: "/v1/orders/export",
                        server: :production,
                        http_status: 422,
                        num_retries: 0,
                        request_id: "req_raw",
                        error: ^error
                      }}
    end

    test "stream_request reports the status without changing what fun receives" do
      headers = [{"rndr-id", "req_stream"}]
      PolarExpress.Test.stub(fn _req -> {503, headers, "unavailable"} end)

      client = PolarExpress.client("pk_test_123")

      assert {:ok, chunks} = stream(client, :get, "/v1/orders/export")

      assert Enum.reverse(chunks) == [status: 503, headers: headers, data: "unavailable"]
      assert_receive {:telemetry, :start, _, %{method: :get, path: "/v1/orders/export"}}

      assert_receive {:telemetry, :stop, %{duration: _},
                      %{http_status: 503, num_retries: 0, request_id: "req_stream"}}
    end

    test "stream_request reports connection failures" do
      client = %{PolarExpress.client("pk_test_123") | base_url: "http://localhost:1"}

      assert {:error, %PolarExpress.Error{type: :api_connection_error} = error} =
               stream(client, :get, "/v1/orders/export")

      assert_receive {:telemetry, :stop, _, %{http_status: nil, error: ^error}}
    end

    test "an exception inside the request emits an exception event" do
      client = PolarExpress.client("pk_test_123")
      PolarExpress.Test.stub(fn _req -> raise "boom" end)

      assert_raise RuntimeError, "boom", fn ->
        Client.request(client, :get, "/v1/orders/")
      end

      assert_receive {:telemetry, :exception, _, %{path: "/v1/orders/", kind: :error}}
    end
  end

  # Telemetry handlers are global but run in the emitting process, so forwarding
  # only this process's events keeps concurrent tests out.
  def handle_telemetry_event([_, _, stage], measurements, metadata, pid) do
    if self() == pid, do: send(pid, {:telemetry, stage, measurements, metadata})
  end

  defp attach_telemetry(stages) do
    id = make_ref()
    events = Enum.map(stages, &[:polar_express, :request, &1])
    :ok = :telemetry.attach_many(id, events, &__MODULE__.handle_telemetry_event/4, self())
    on_exit(fn -> :telemetry.detach(id) end)
  end

  defp retrying_client, do: PolarExpress.client("pk_test_123", max_retries: 2)

  # Stubs an endpoint that always fails, counting the attempts made.
  defp stub_responses(status, headers) do
    Process.put(:attempts, 0)

    PolarExpress.Test.stub(fn _req ->
      Process.put(:attempts, Process.get(:attempts) + 1)
      {status, headers, ~s({"detail": "failed"})}
    end)
  end

  defp attempts, do: Process.get(:attempts)

  # Collects the chunks a stream delivers, newest first.
  defp stream(client, method, path, opts \\ []) do
    Client.stream_request(client, method, path, &[&1 | &2], [], opts)
  end

  defp call(:request, client, method, path, opts), do: Client.request(client, method, path, opts)

  defp call(:raw_request, client, method, path, opts),
    do: Client.raw_request(client, method, path, opts)

  defp call(:stream_request, client, method, path, opts),
    do: stream(client, method, path, opts)
end
