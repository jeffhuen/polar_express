# File generated from our OpenAPI spec
defmodule PolarExpress.Services.OrdersService do
  @moduledoc """
  Orders

  Orders API operations.
  """
  alias PolarExpress.Client

  @doc """
  Create Order

  Create a draft order for an off-session charge against a saved payment
  method. The order is created with `status=draft` and no invoice number;
  call `POST /v1/orders/{id}/finalize` to attempt the charge.

  The organization must have the `off_session_charges_enabled` feature flag.

  **Scopes**: `orders:write`

  See `PolarExpress.Params.OrdersCreateOrderParams` for parameter details.
  """
  @spec create_order(Client.t(), map(), keyword()) ::
          {:ok, PolarExpress.Schemas.Order.t()} | {:error, PolarExpress.Error.t()}
  def create_order(client, params \\ %{}, opts \\ []) do
    Client.request(
      client,
      :post,
      "/v1/orders/",
      Keyword.merge(opts, params: params, resource: PolarExpress.Schemas.Order)
    )
  end

  @doc """
  Export Orders

  Export orders as a CSV file.

  **Scopes**: `orders:read`

  See `PolarExpress.Params.OrdersExportOrdersParams` for parameter details.
  """
  @spec export_orders(Client.t(), map(), keyword()) ::
          {:ok, Client.raw_response()} | {:error, PolarExpress.Error.t()}
  def export_orders(client, params \\ %{}, opts \\ []) do
    Client.raw_request(client, :get, "/v1/orders/export", Keyword.merge(opts, params: params))
  end

  @doc """
  Finalize Order

  Finalize a draft order and synchronously attempt an off-session charge.

  On success, the order transitions to `paid` and benefit grants fire
  before the response returns. On failure (decline, missing payment method,
  SCA challenge), the order stays in `draft` and a 4xx error is returned.

  If the charge requires customer authentication (`PaymentActionRequired`),
  send the customer to `https://polar.sh//portal/orders//pay`
  (`https://sandbox.polar.sh/...` in the sandbox) to authenticate and pay it in
  the customer portal.

  The request fails with 412 if the order is not in `draft` status.

  **Scopes**: `orders:write`

  See `PolarExpress.Params.OrdersFinalizeOrderParams` for parameter details.
  """
  @spec finalize_order(Client.t(), String.t(), map(), keyword()) ::
          {:ok, PolarExpress.Schemas.Order.t()} | {:error, PolarExpress.Error.t()}
  def finalize_order(client, id, params \\ %{}, opts \\ []) do
    Client.request(
      client,
      :post,
      "/v1/orders/#{id}/finalize",
      Keyword.merge(opts, params: params, resource: PolarExpress.Schemas.Order)
    )
  end

  @doc """
  Generate Order Invoice

  Trigger generation of an order's invoice.

  **Scopes**: `orders:read`

  See `PolarExpress.Params.OrdersGenerateOrderInvoiceParams` for parameter details.
  """
  @spec generate_order_invoice(Client.t(), String.t(), map(), keyword()) ::
          {:ok, Client.response_data()} | {:error, PolarExpress.Error.t()}
  def generate_order_invoice(client, id, params \\ %{}, opts \\ []) do
    Client.request(client, :post, "/v1/orders/#{id}/invoice", Keyword.merge(opts, params: params))
  end

  @doc """
  Get Order

  Get an order by ID.

  **Scopes**: `orders:read`

  See `PolarExpress.Params.OrdersGetOrderParams` for parameter details.
  """
  @spec get_order(Client.t(), String.t(), map(), keyword()) ::
          {:ok, PolarExpress.Schemas.Order.t()} | {:error, PolarExpress.Error.t()}
  def get_order(client, id, params \\ %{}, opts \\ []) do
    Client.request(
      client,
      :get,
      "/v1/orders/#{id}",
      Keyword.merge(opts, params: params, resource: PolarExpress.Schemas.Order)
    )
  end

  @doc """
  Get Order Invoice

  Get an order's invoice data.

  **Scopes**: `orders:read`

  See `PolarExpress.Params.OrdersGetOrderInvoiceParams` for parameter details.
  """
  @spec get_order_invoice(Client.t(), String.t(), map(), keyword()) ::
          {:ok, PolarExpress.Schemas.OrderInvoice.t()} | {:error, PolarExpress.Error.t()}
  def get_order_invoice(client, id, params \\ %{}, opts \\ []) do
    Client.request(
      client,
      :get,
      "/v1/orders/#{id}/invoice",
      Keyword.merge(opts, params: params, resource: PolarExpress.Schemas.OrderInvoice)
    )
  end

  @doc """
  Get Order Receipt

  Get a presigned URL to download an order's receipt PDF.

  **Scopes**: `orders:read`

  See `PolarExpress.Params.OrdersGetOrderReceiptParams` for parameter details.
  """
  @spec get_order_receipt(Client.t(), String.t(), map(), keyword()) ::
          {:ok, PolarExpress.Schemas.OrderReceipt.t()} | {:error, PolarExpress.Error.t()}
  def get_order_receipt(client, id, params \\ %{}, opts \\ []) do
    Client.request(
      client,
      :get,
      "/v1/orders/#{id}/receipt",
      Keyword.merge(opts, params: params, resource: PolarExpress.Schemas.OrderReceipt)
    )
  end

  @doc """
  List Orders

  List orders.

  **Scopes**: `orders:read`

  See `PolarExpress.Params.OrdersListOrdersParams` for parameter details.
  """
  @spec list_orders(Client.t(), map(), keyword()) ::
          {:ok, PolarExpress.ListObject.t()} | {:error, PolarExpress.Error.t()}
  def list_orders(client, params \\ %{}, opts \\ []) do
    Client.request(
      client,
      :get,
      "/v1/orders/",
      Keyword.merge(opts, params: params, resource: PolarExpress.Schemas.Order)
    )
  end

  @doc """
  Update Order

  Update an order.

  **Scopes**: `orders:write`

  See `PolarExpress.Params.OrdersUpdateOrderParams` for parameter details.
  """
  @spec update_order(Client.t(), String.t(), map(), keyword()) ::
          {:ok, PolarExpress.Schemas.Order.t()} | {:error, PolarExpress.Error.t()}
  def update_order(client, id, params \\ %{}, opts \\ []) do
    Client.request(
      client,
      :patch,
      "/v1/orders/#{id}",
      Keyword.merge(opts, params: params, resource: PolarExpress.Schemas.Order)
    )
  end
end
