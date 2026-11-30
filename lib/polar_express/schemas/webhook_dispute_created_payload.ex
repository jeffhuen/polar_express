# File generated from our OpenAPI spec
defmodule PolarExpress.Schemas.WebhookDisputeCreatedPayload do
  @moduledoc """
  WebhookDisputeCreatedPayload

  Sent when a dispute is opened on a payment.

  **Discord & Slack support:** Basic
  """

  @typedoc """
  * `api_version`
  * `data`
  * `timestamp` - Format: date-time.
  * `type`
  """
  @type t :: %__MODULE__{}

  defstruct [:api_version, :data, :timestamp, :type]

  @schema_name "WebhookDisputeCreatedPayload"
  def schema_name, do: @schema_name

  def __inner_types__ do
    %{
      "data" => PolarExpress.Schemas.Dispute
    }
  end

  def __date_fields__, do: [:timestamp]
end
