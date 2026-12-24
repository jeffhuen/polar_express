defmodule PolarExpressTest do
  use ExUnit.Case

  test "client/1 creates a client with defaults" do
    client = PolarExpress.client("pk_test_123")
    assert client.api_key == "pk_test_123"
    assert client.base_url == "https://api.polar.sh"
    assert client.max_retries == 2
    assert client.finch == PolarExpress.Finch
  end

  test "client/1 with sandbox server" do
    client = PolarExpress.client("pk_test_123", server: :sandbox)
    assert client.base_url == "https://sandbox-api.polar.sh"
  end

  test "client/1 with production server" do
    client = PolarExpress.client("pk_test_123", server: :production)
    assert client.base_url == "https://api.polar.sh"
  end

  test "an explicit base_url wins over :server" do
    client =
      PolarExpress.client("pk_test_123", server: :sandbox, base_url: "http://localhost:4000")

    assert client.base_url == "http://localhost:4000"
  end

  test "unknown servers are rejected instead of falling back to production" do
    for server <- [:sanbox, "sandbox"] do
      assert_raise ArgumentError, ~r/:server/, fn ->
        PolarExpress.client("pk_test_123", server: server)
      end
    end
  end

  test "a nil server means unset, and :server is unused beside an explicit base_url" do
    assert PolarExpress.client("pk_test_123", server: nil).base_url == "https://api.polar.sh"

    client = PolarExpress.client("pk_test_123", server: :test, base_url: "http://localhost")
    assert client.base_url == "http://localhost"
  end

  test "client/2 accepts options" do
    client =
      PolarExpress.client("pk_test_123",
        server: :sandbox,
        max_retries: 5
      )

    assert client.base_url == "https://sandbox-api.polar.sh"
    assert client.max_retries == 5
  end

  test "client/0 requires explicit credentials" do
    assert_raise ArgumentError, ~r/pass an API key explicitly/, fn ->
      PolarExpress.client()
    end
  end

  test "child_spec/1 returns a Finch child spec" do
    spec = PolarExpress.child_spec([])

    assert spec.id == PolarExpress.Finch
    assert spec.start == {Finch, :start_link, [[name: PolarExpress.Finch]]}
  end

  test "application callback is not auto-started" do
    refute Keyword.has_key?(PolarExpress.MixProject.application(), :mod)
  end

  test "version/0 returns a version string" do
    assert is_binary(PolarExpress.version())
    assert PolarExpress.version() =~ ~r/^\d+\.\d+\.\d+/
  end
end
