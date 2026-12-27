defmodule PolarExpress.ListObject do
  @moduledoc """
  Represents a Polar paginated list response.

  Polar API responses use `items` for the data array and `pagination` for
  metadata: `total_count` and `max_page`. Lists that Polar paginates by cursor
  report `has_next_page` instead, and leave the other two `nil`.

  ## Auto-paging

      client = PolarExpress.client("polar_oat_...")

      {:ok, page} =
        PolarExpress.Services.CustomersService.list_customers(client, %{limit: 100})

      page
      |> PolarExpress.ListObject.auto_paging_stream(client)
      |> Enum.take(250)
  """

  alias PolarExpress.Client

  @type pagination :: %{
          required(:total_count) => non_neg_integer() | nil,
          required(:max_page) => non_neg_integer() | nil,
          optional(:has_next_page) => boolean()
        }

  @type t :: %__MODULE__{
          items: [struct() | map()] | nil,
          pagination: pagination() | nil,
          request: %{path: String.t(), opts: keyword()} | nil
        }

  # `request` is hidden from `inspect/1` because its opts may hold an API key.
  @derive {Inspect, except: [:request]}
  defstruct [:items, :pagination, :request]

  @doc """
  Returns a lazy `Stream` that yields every item from `page` through the last page.

  Later pages are requested by `page` number, starting after the page that was
  originally requested, and only when the stream is consumed that far. They
  reuse the params and options of the request that returned `page` (filters,
  `limit`, item type, `:api_key`, ...); `opts` override them, with `:params`
  merged key by key.

  `path` defaults to the path of that request, so leave it out for a page that a
  service or `PolarExpress.Client.request/4` returned. Pass it only for a page
  you built yourself; without it, such a page raises `ArgumentError`. To pass
  `opts` and keep the default, pass `nil`:

      PolarExpress.ListObject.auto_paging_stream(page, client, nil, params: %{limit: 50})

  Raises `PolarExpress.Error` if a later page cannot be fetched.
  """
  @spec auto_paging_stream(t(), Client.t(), String.t() | nil, keyword()) :: Enumerable.t()
  def auto_paging_stream(%__MODULE__{} = page, client, path \\ nil, opts \\ []) do
    path = path || request_path(page)
    request_opts = if page.request, do: page.request.opts, else: []
    params = Map.merge(string_params(request_opts), string_params(opts))

    opts =
      request_opts
      |> Keyword.merge(opts)
      |> Keyword.put(:params, params)

    {page, page_number(params["page"])}
    |> Stream.unfold(fn
      nil ->
        nil

      {source, number} ->
        current = load_page(source, number, client, path, opts)
        next = if more_pages?(current.pagination, number), do: {:fetch, number + 1}
        {current.items || [], next}
    end)
    |> Stream.flat_map(& &1)
  end

  defp request_path(%__MODULE__{request: %{path: path}}), do: path

  defp request_path(%__MODULE__{request: nil}) do
    raise ArgumentError,
          "this page does not know the request that returned it; " <>
            "pass the path to auto_paging_stream/4"
  end

  # String keys, so that `:page` and `"page"` are never both sent.
  defp string_params(opts) do
    opts[:params]
    |> Client.normalize_params()
    |> Map.new(fn {key, value} -> {to_string(key), value} end)
  end

  defp page_number(nil), do: 1
  defp page_number(number) when is_integer(number), do: number
  defp page_number(number) when is_binary(number), do: String.to_integer(number)

  defp load_page(%__MODULE__{} = page, _number, _client, _path, _opts), do: page

  defp load_page(:fetch, number, client, path, opts) do
    opts = Keyword.update!(opts, :params, &Map.put(&1, "page", number))

    case Client.request(client, :get, path, opts) do
      {:ok, %__MODULE__{} = page} -> page
      {:error, error} -> raise error
    end
  end

  defp more_pages?(%{has_next_page: has_next_page}, _number), do: has_next_page == true

  defp more_pages?(%{max_page: max_page}, number) when is_integer(max_page),
    do: number < max_page

  defp more_pages?(_pagination, _number), do: false
end
