defmodule PolarExpress.ListObjectTest do
  use ExUnit.Case, async: true

  alias PolarExpress.ListObject

  # -- Page-based ListObject auto-paging ---------------------------------------

  describe "ListObject.auto_paging_stream/4" do
    test "single page (max_page == 1) yields items and stops" do
      PolarExpress.Test.stub(fn _req ->
        flunk("should not fetch another page")
      end)

      page = %ListObject{
        items: [
          %{"id" => "cust_1", "name" => "Alice"},
          %{"id" => "cust_2", "name" => "Bob"}
        ],
        pagination: %{total_count: 2, max_page: 1}
      }

      client = PolarExpress.client("polar_test_123")
      items = page |> ListObject.auto_paging_stream(client, "/v1/customers/") |> Enum.to_list()

      assert [_, _] = items
      assert %{"id" => "cust_1"} = hd(items)
    end

    test "multi-page iteration uses page numbers" do
      Process.put(:page_call, 0)

      PolarExpress.Test.stub(fn %{url: url} ->
        call = Process.get(:page_call)
        Process.put(:page_call, call + 1)

        assert url =~ "page=2"

        {200, [],
         JSON.encode!(%{
           "items" => [%{"id" => "cust_3", "name" => "Charlie"}],
           "pagination" => %{"total_count" => 3, "max_page" => 2}
         })}
      end)

      page = %ListObject{
        items: [
          %{"id" => "cust_1", "name" => "Alice"},
          %{"id" => "cust_2", "name" => "Bob"}
        ],
        pagination: %{total_count: 3, max_page: 2}
      }

      client = PolarExpress.client("polar_test_123")
      items = page |> ListObject.auto_paging_stream(client, "/v1/customers/") |> Enum.to_list()

      assert [_, _, _] = items
      assert Enum.map(items, & &1["id"]) == ["cust_1", "cust_2", "cust_3"]
      assert Process.get(:page_call) == 1
    end

    test "three pages iteration" do
      Process.put(:page_call, 0)

      PolarExpress.Test.stub(fn %{url: url} ->
        call = Process.get(:page_call)
        Process.put(:page_call, call + 1)

        case call do
          0 ->
            assert url =~ "page=2"

            {200, [],
             JSON.encode!(%{
               "items" => [%{"id" => "cust_3"}],
               "pagination" => %{"total_count" => 4, "max_page" => 3}
             })}

          1 ->
            assert url =~ "page=3"

            {200, [],
             JSON.encode!(%{
               "items" => [%{"id" => "cust_4"}],
               "pagination" => %{"total_count" => 4, "max_page" => 3}
             })}
        end
      end)

      page = %ListObject{
        items: [
          %{"id" => "cust_1"},
          %{"id" => "cust_2"}
        ],
        pagination: %{total_count: 4, max_page: 3}
      }

      client = PolarExpress.client("polar_test_123")
      items = page |> ListObject.auto_paging_stream(client, "/v1/customers/") |> Enum.to_list()

      assert Enum.map(items, & &1["id"]) == ["cust_1", "cust_2", "cust_3", "cust_4"]
      assert Process.get(:page_call) == 2
    end

    test "raises when a later page cannot be fetched" do
      PolarExpress.Test.stub(fn _req ->
        {500, [], ~s({"error": "InternalServerError", "detail": "Internal error"})}
      end)

      page = %ListObject{
        items: [%{"id" => "cust_1"}],
        pagination: %{total_count: 10, max_page: 5}
      }

      client = PolarExpress.client("polar_test_123", max_retries: 0)
      stream = ListObject.auto_paging_stream(page, client, "/v1/customers/")

      error =
        assert_raise PolarExpress.Error, "Internal error", fn -> Enum.to_list(stream) end

      assert error.http_status == 500
    end

    test "laziness -- Enum.take does not exhaust all pages" do
      Process.put(:page_call, 0)

      PolarExpress.Test.stub(fn _req ->
        Process.put(:page_call, Process.get(:page_call) + 1)

        {200, [],
         JSON.encode!(%{
           "items" => [%{"id" => "cust_next"}],
           "pagination" => %{"total_count" => 100, "max_page" => 50}
         })}
      end)

      page = %ListObject{
        items: [
          %{"id" => "cust_1"},
          %{"id" => "cust_2"},
          %{"id" => "cust_3"}
        ],
        pagination: %{total_count: 100, max_page: 50}
      }

      client = PolarExpress.client("polar_test_123")
      # Take only 4 items from a large stream -- should not fetch all pages
      items = page |> ListObject.auto_paging_stream(client, "/v1/customers/") |> Enum.take(4)

      assert [_, _, _, _] = items
      assert Process.get(:page_call) == 1
    end

    test "does not fetch a page until the stream reaches it" do
      PolarExpress.Test.stub(fn _req -> flunk("should not fetch another page") end)

      page = %ListObject{
        items: [%{"id" => "cust_1"}, %{"id" => "cust_2"}],
        pagination: %{total_count: 4, max_page: 2}
      }

      client = PolarExpress.client("polar_test_123")
      items = page |> ListObject.auto_paging_stream(client, "/v1/customers/") |> Enum.take(2)

      assert Enum.map(items, & &1["id"]) == ["cust_1", "cust_2"]
    end

    test "nil pagination defaults to single page" do
      PolarExpress.Test.stub(fn _req ->
        flunk("should not fetch another page")
      end)

      page = %ListObject{
        items: [%{"id" => "cust_1"}],
        pagination: nil
      }

      client = PolarExpress.client("polar_test_123")
      items = page |> ListObject.auto_paging_stream(client, "/v1/customers/") |> Enum.to_list()

      assert [_] = items
    end
  end

  describe "auto_paging_stream/4 with a page returned by Client.request" do
    test "later pages keep the original params, item type and api_key, starting after the requested page" do
      test_pid = self()

      PolarExpress.Test.stub(fn %{url: url, headers: headers} ->
        query = url |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()
        send(test_pid, {:request, query, List.keyfind(headers, "authorization", 0)})
        list_response("cust_" <> query["page"], %{"total_count" => 3, "max_page" => 3})
      end)

      client = PolarExpress.client("polar_test_123")

      {:ok, page} =
        PolarExpress.Client.request(client, :get, "/v1/customers/",
          params: %{page: 2, limit: 1},
          resource: PolarExpress.Test.Fixtures.Customer,
          api_key: "polar_other"
        )

      items = page |> ListObject.auto_paging_stream(client, "/v1/customers/") |> Enum.to_list()

      assert [
               %PolarExpress.Test.Fixtures.Customer{id: "cust_2"},
               %PolarExpress.Test.Fixtures.Customer{id: "cust_3"}
             ] = items

      auth = {"authorization", "Bearer polar_other"}
      assert_received {:request, %{"page" => "2", "limit" => "1"}, ^auth}
      assert_received {:request, %{"page" => "3", "limit" => "1"}, ^auth}
      refute_received {:request, _, _}
    end

    test "caller params override the original ones key by key, sending page only once" do
      test_pid = self()

      PolarExpress.Test.stub(fn %{url: url} ->
        query = URI.parse(url).query
        send(test_pid, {:query, query |> URI.query_decoder() |> Enum.sort()})
        list_response("cust_1", %{"total_count" => 2, "max_page" => 2})
      end)

      client = PolarExpress.client("polar_test_123")

      {:ok, page} =
        PolarExpress.Client.request(client, :get, "/v1/customers/",
          params: %{page: 1, limit: 1, query: "a"}
        )

      assert_received {:query, _}

      page
      |> ListObject.auto_paging_stream(client, "/v1/customers/", params: %{"limit" => 5})
      |> Stream.run()

      assert_received {:query, [{"limit", "5"}, {"page", "2"}, {"query", "a"}]}
    end

    test "does not expose the request options when inspected" do
      PolarExpress.Test.stub(fn _req ->
        list_response("cust_1", %{"total_count" => 1, "max_page" => 1})
      end)

      client = PolarExpress.client("polar_test_123")

      {:ok, page} =
        PolarExpress.Client.request(client, :get, "/v1/customers/", api_key: "polar_secret")

      refute inspect(page) =~ "polar_secret"
    end

    test "follows cursor pagination by page number until has_next_page is false" do
      PolarExpress.Test.stub(fn %{url: url} ->
        case URI.parse(url).query do
          nil -> list_response("evt_1", %{"has_next_page" => true})
          "page=2" -> list_response("evt_2", %{"has_next_page" => true})
          "page=3" -> list_response("evt_3", %{"has_next_page" => false})
        end
      end)

      client = PolarExpress.client("polar_test_123")
      {:ok, page} = PolarExpress.Client.request(client, :get, "/v1/events/")

      items = page |> ListObject.auto_paging_stream(client, "/v1/events/") |> Enum.to_list()

      assert Enum.map(items, & &1["id"]) == ["evt_1", "evt_2", "evt_3"]
    end

    test "without a path, later pages come from the path of the original request" do
      test_pid = self()

      PolarExpress.Test.stub(fn %{url: url} ->
        uri = URI.parse(url)
        send(test_pid, {:request, uri.path, uri.query |> URI.decode_query()})
        list_response("ord_1", %{"total_count" => 2, "max_page" => 2})
      end)

      client = PolarExpress.client("polar_test_123")

      {:ok, page} =
        PolarExpress.Client.request(client, :get, "/v1/orders/", params: %{customer_id: "cust_1"})

      assert_received {:request, "/v1/orders/" = path, %{"customer_id" => "cust_1"}}

      assert [_, _] = page |> ListObject.auto_paging_stream(client) |> Enum.to_list()
      assert_received {:request, ^path, %{"customer_id" => "cust_1", "page" => "2"}}

      page |> ListObject.auto_paging_stream(client, nil, params: %{limit: 5}) |> Stream.run()
      assert_received {:request, ^path, %{"limit" => "5", "page" => "2"}}
    end

    test "without a path, a page that no request returned raises before streaming" do
      client = PolarExpress.client("polar_test_123")

      assert_raise ArgumentError, ~r/pass the path/, fn ->
        ListObject.auto_paging_stream(%ListObject{items: []}, client)
      end
    end
  end

  defp list_response(id, pagination) do
    {200, [], JSON.encode!(%{"items" => [%{"id" => id}], "pagination" => pagination})}
  end
end
