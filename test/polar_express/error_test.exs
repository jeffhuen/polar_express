defmodule PolarExpress.ErrorTest do
  use ExUnit.Case, async: true

  alias PolarExpress.Error

  describe "from_response/3" do
    test "parses a 401 authentication error" do
      body = JSON.encode!(%{"detail" => "Invalid API key"})
      error = Error.from_response(401, body, [{"rndr-id", "req_abc"}])

      assert error.type == :authentication_error
      assert error.message == "Invalid API key"
      assert error.http_status == 401
      assert error.request_id == "req_abc"
    end

    test "parses a 403 forbidden error" do
      body = JSON.encode!(%{"detail" => "Forbidden"})
      error = Error.from_response(403, body, [])
      assert error.type == :forbidden_error
    end

    test "parses a 404 not found error" do
      body = JSON.encode!(%{"error" => "ResourceNotFound", "detail" => "Resource not found"})
      error = Error.from_response(404, body, [])

      assert error.type == :not_found_error
      assert error.detail == "Resource not found"
      assert error.error_code == "ResourceNotFound"
    end

    test "parses a 422 validation error" do
      body =
        JSON.encode!(%{
          "type" => "HttpValidationError",
          "detail" => "Invalid parameters"
        })

      error = Error.from_response(422, body, [])

      assert error.type == :validation_error
      assert error.detail == "Invalid parameters"
    end

    test "parses a 429 rate limit error with retry-after" do
      body = JSON.encode!(%{"detail" => "Too many requests"})
      error = Error.from_response(429, body, [{"retry-after", "2.5"}])

      assert error.type == :rate_limit_error
      assert error.retry_after == 2.5
    end

    test "keeps Polar's error name in error_code and types by status" do
      body =
        JSON.encode!(%{"error" => "AlreadyCanceledSubscription", "detail" => "Already canceled"})

      error = Error.from_response(403, body, [])

      assert error.type == :forbidden_error
      assert error.error_code == "AlreadyCanceledSubscription"
      assert error.detail == "Already canceled"
    end

    test "falls back to api_error for unknown types" do
      body = JSON.encode!(%{"detail" => "Something went wrong"})
      error = Error.from_response(500, body, [])
      assert error.type == :api_error
    end

    test "falls back to status for unknown response body types" do
      body = JSON.encode!(%{"type" => "BrandNewPolarError", "detail" => "Not found"})
      error = Error.from_response(404, body, [])
      assert error.type == :not_found_error
      assert error.error_code == "BrandNewPolarError"
    end

    test "handles unparseable body gracefully" do
      error = Error.from_response(500, "not json", [])
      assert error.type == :api_error
      assert error.http_body == "not json"
    end

    test "identifies a request by Rndr-Id, or by CF-Ray when Cloudflare answered" do
      cloudflare = [{"cf-ray", "ray_1"}]

      assert Error.from_response(500, "{}", cloudflare ++ [{"rndr-id", "req_1"}]).request_id ==
               "req_1"

      assert Error.from_response(522, "", cloudflare).request_id == "ray_1"
      assert Error.from_response(500, "{}", []).request_id == nil
    end
  end

  describe "from_response/3 with Polar error bodies" do
    test "a struct without a message still has an exception message" do
      assert Exception.message(%Error{}) == "Polar API error"
    end

    test "renders a validation detail list as the message and keeps its structure" do
      detail = [
        %{"loc" => ["body", "email"], "msg" => "field required", "type" => "missing"},
        %{"loc" => ["body", "items", 0], "msg" => "not an object", "type" => "dict_type"}
      ]

      body = JSON.encode!(%{"error" => "RequestValidationError", "detail" => detail})
      error = Error.from_response(422, body, [])

      assert error.type == :validation_error
      assert error.message == "body.email: field required; body.items.0: not an object"
      assert error.detail == detail
    end

    test "always has a readable message" do
      for body <- ["", "<html>Bad Gateway</html>", "[1, 2]", ~s("oops"), "null", "{}"] do
        error = Error.from_response(502, body, [])

        assert error.type == :api_error
        assert error.message == "Polar API request failed with HTTP status 502"
        assert error.http_body == body
      end
    end

    test "uses the OAuth error description" do
      body = JSON.encode!(%{"error" => "invalid_grant", "error_description" => "Code expired"})
      error = Error.from_response(400, body, [])

      assert error.message == "Code expired"
      assert error.error_code == "invalid_grant"
    end
  end

  test "can be raised as an exception" do
    body = JSON.encode!(%{"error" => "ResourceNotFound", "detail" => "Not found"})

    assert_raise Error, "Not found", fn -> raise Error.from_response(404, body, []) end
  end

  describe "connection_error/1" do
    test "creates a connection error" do
      error = Error.connection_error("Connection refused")
      assert error.type == :api_connection_error
      assert error.message == "Connection refused"
    end
  end

  describe "signature_verification_error/1" do
    test "creates a signature error" do
      error = Error.signature_verification_error("Bad signature")
      assert error.type == :signature_verification_error
      assert error.message == "Bad signature"
    end
  end

  describe "retryable?/1" do
    test "connection errors are retryable" do
      assert Error.retryable?(Error.connection_error("timeout"))
    end

    test "500+ server errors are retryable" do
      assert Error.retryable?(%Error{http_status: 500})
      assert Error.retryable?(%Error{http_status: 503})
    end

    test "errors without an HTTP response are not retryable" do
      refute Error.retryable?(Error.signature_verification_error("Bad signature"))
    end

    test "429 rate limit and 408 timeout errors are retryable" do
      assert Error.retryable?(%Error{http_status: 429})
      assert Error.retryable?(%Error{http_status: 408})
    end

    test "400 errors are not retryable" do
      refute Error.retryable?(%Error{http_status: 400})
    end

    test "401 errors are not retryable" do
      refute Error.retryable?(%Error{http_status: 401})
    end

    test "404 errors are not retryable" do
      refute Error.retryable?(%Error{http_status: 404})
    end
  end

  describe "retryable?/2" do
    test "a failure that may have reached Polar is safe to repeat only for idempotent methods" do
      failures = [
        Error.connection_error("timeout")
        | for(status <- [408, 500, 502, 503, 504], do: %Error{http_status: status})
      ]

      for error <- failures do
        for method <- [:get, :head, :put, :delete], do: assert(Error.retryable?(error, method))
        for method <- [:post, :patch], do: refute(Error.retryable?(error, method))
      end
    end

    test "a POST or PATCH is safe to repeat after a 429 that says when to retry" do
      for method <- [:post, :patch] do
        assert Error.retryable?(%Error{http_status: 429, retry_after: 1.0}, method)
        refute Error.retryable?(%Error{http_status: 429}, method)
      end

      assert Error.retryable?(%Error{http_status: 429}, :get)
    end

    test "errors that a repeat cannot fix are never retryable" do
      for error <- [%Error{http_status: 422}, Error.signature_verification_error("Bad")],
          method <- [:get, :post] do
        refute Error.retryable?(error, method)
      end
    end
  end
end
