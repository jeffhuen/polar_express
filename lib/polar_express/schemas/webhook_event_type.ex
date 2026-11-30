# File generated from our OpenAPI spec
defmodule PolarExpress.Schemas.WebhookEventType do
  @moduledoc "WebhookEventType enum. Possible values: `checkout.created`, `checkout.updated`, `checkout.expired`, `customer.created`, `customer.updated`, `customer.deleted`, `customer.state_changed`, `customer_seat.assigned`, `customer_seat.claimed`, `customer_seat.revoked`, `member.created`, `member.updated`, `member.deleted`, `order.created`, `order.updated`, `order.paid`, `order.refunded`, `subscription.created`, `subscription.updated`, `subscription.active`, `subscription.canceled`, `subscription.uncanceled`, `subscription.cycled`, `subscription.revoked`, `subscription.past_due`, `subscription.paused`, `subscription.resumed`, `subscription.migrated`, `refund.created`, `refund.updated`, `dispute.created`, `dispute.updated`, `product.created`, `product.updated`, `discount.created`, `discount.updated`, `discount.deleted`, `benefit.created`, `benefit.updated`, `benefit_grant.created`, `benefit_grant.cycled`, `benefit_grant.updated`, `benefit_grant.revoked`, `organization.updated`."

  @type t :: String.t()

  @values [
    "checkout.created",
    "checkout.updated",
    "checkout.expired",
    "customer.created",
    "customer.updated",
    "customer.deleted",
    "customer.state_changed",
    "customer_seat.assigned",
    "customer_seat.claimed",
    "customer_seat.revoked",
    "member.created",
    "member.updated",
    "member.deleted",
    "order.created",
    "order.updated",
    "order.paid",
    "order.refunded",
    "subscription.created",
    "subscription.updated",
    "subscription.active",
    "subscription.canceled",
    "subscription.uncanceled",
    "subscription.cycled",
    "subscription.revoked",
    "subscription.past_due",
    "subscription.paused",
    "subscription.resumed",
    "subscription.migrated",
    "refund.created",
    "refund.updated",
    "dispute.created",
    "dispute.updated",
    "product.created",
    "product.updated",
    "discount.created",
    "discount.updated",
    "discount.deleted",
    "benefit.created",
    "benefit.updated",
    "benefit_grant.created",
    "benefit_grant.cycled",
    "benefit_grant.updated",
    "benefit_grant.revoked",
    "organization.updated"
  ]

  @doc "List of valid enum values."
  def values, do: @values

  @schema_name "WebhookEventType"
  def schema_name, do: @schema_name
end
