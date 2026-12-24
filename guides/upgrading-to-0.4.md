# Upgrade from 0.3 to 0.4

PolarExpress 0.4 targets Polar API version `2027-01`. PolarExpress 0.3 targets `2026-10`. This guide covers the changes you make in your own code. The [changelog](../CHANGELOG.md) lists every change.

If you use 0.2, first make the changes in the Breaking section of the 0.3.0 changelog entry.

The first two steps and the last step apply to every app. The steps between them apply only if your code uses what they name, and each of those starts with that condition.

## Update the dependency and compile

Change the requirement in `mix.exs`:

```elixir
{:polar_express, "~> 0.4.0"}
```

Then run:

```bash
mix deps.update polar_express
mix compile
```

The compiler reports removed modules and struct literals that use a removed key. It cannot report a removed field that you read as `struct.field`, because that fails at run time with a `KeyError`. Search your code for the names in the steps below, and run your tests.

## Check the API version

The client sends `Polar-Version: 2027-01` on every request. `PolarExpress.APIVersion.version/0` returns that value.

Polar makes `2027-01` its Current version on 11 January 2027. From then on `2026-10`, which 0.3 sends, is deprecated. Polar removes it at the next quarterly release and then answers requests for it with `404 Not Found`. Upgrade before that. If every request fails with `404`, check the version first.

Do not send an older version with 0.4. The structs match `2027-01`, so a response for an older version can have fields that the structs do not know. To send another version for a client or for one request, pass `:api_version`. The `PolarExpress` module documentation describes the option.

## Update webhook endpoints

If you receive webhooks, set the version of each endpoint. A webhook endpoint has its own `api_version`, and a PolarExpress upgrade does not change it. PolarExpress 0.4 casts every event to the structs of `2027-01`. An endpoint that still sends `2026-10` payloads gives events with fields that differ from those structs.

Change an existing endpoint:

```elixir
PolarExpress.Services.WebhooksService.update_webhook_endpoint(client, endpoint_id, %{
  api_version: "2027-01"
})
```

Polar applies the new version to events that it creates afterward. Events that already exist keep their version.

When you create an endpoint, set `api_version` yourself. Polar uses its Current version when you omit it.

## Save webhook secrets when you create them

If you read `secret` from a webhook endpoint, store it yourself instead. Polar returns the secret only when you create an endpoint or reset its secret, in a `WebhookEndpointWithSecret` struct:

```elixir
{:ok, endpoint} =
  PolarExpress.Services.WebhooksService.create_webhook_endpoint(client, %{
    url: "https://example.com/webhooks/polar",
    format: "raw",
    events: ["order.paid"],
    api_version: "2027-01"
  })

endpoint.secret
```

If you lost a secret, call `WebhooksService.reset_webhook_endpoint_secret/2` and save the new one.

## Leave out fields that you do not change

If your update calls pass `nil` for fields that stay the same, remove those keys. Polar now answers `nil` with a validation error for a field that cannot be cleared, such as a product's `name`. A field that can be cleared, such as a product's `description`, still accepts `nil`.

```elixir
# 0.3
PolarExpress.Services.ProductsService.update_product(client, id, %{name: nil, description: "New"})

# 0.4
PolarExpress.Services.ProductsService.update_product(client, id, %{description: "New"})
```

A `PolarExpress.Params` struct already leaves out its `nil` fields.

## Check IDs and event ingestion

If a request sets both a Polar ID and an external ID for the same customer, member or meter, such as `customer_id` and `external_customer_id`, send only one. Polar rejects the request when both are set. For events, one invalid event rejects the whole batch.

If you ingest events for more than one organization, send a separate request with each organization's token. Polar answers a token for several organizations with `403`.

## Replace fixed discount amounts

If you create or read fixed discounts, replace `amount` and `currency` with `amounts`. `amounts` maps a currency code to an amount.

```elixir
# 0.3
PolarExpress.Services.DiscountsService.create_discount(client, %{
  type: "fixed",
  name: "Launch",
  duration: "once",
  amount: 500,
  currency: "usd"
})

# 0.4
PolarExpress.Services.DiscountsService.create_discount(client, %{
  type: "fixed",
  name: "Launch",
  duration: "once",
  amounts: %{"usd" => 500}
})
```

Where you read `discount.amount`, read `discount.amounts["usd"]`. The change covers the checkout discount structs, the `Discount*` structs, and `DiscountUpdate`.

## Replace seat tiers

If you create or read seat-based prices, replace `seat_tiers` with `tiers`.

```elixir
# 0.3
%{
  amount_type: "seat_based",
  price_currency: "usd",
  seat_tiers: %{
    seat_tier_type: "volume",
    tiers: [
      %{min_seats: 1, max_seats: 10, price_per_seat: 1000},
      %{min_seats: 11, max_seats: nil, price_per_seat: 800}
    ]
  }
}

# 0.4
%{
  amount_type: "seat_based",
  price_currency: "usd",
  minimum_units: 1,
  tiers: %{
    type: "volume",
    tiers: [
      %{bound: 10, unit_amount: 1000},
      %{bound: nil, unit_amount: 800}
    ]
  }
}
```

A tier now ends at its `bound` and starts where the previous tier ended. The first tier starts at zero. Use `bound: nil` for a last tier that has no upper limit. `unit_amount` replaces `price_per_seat` and is in cents.

`minimum_units` is the smallest quantity that a customer can buy. It defaults to 1. Polar takes `maximum_units` from the bound of the last tier, so you read it on a price but do not send it.

Where you read `price.seat_tiers`, read `price.tiers`.

## Update checkouts and checkout links

If you read `product_price_id` from a checkout, read `product_id`. Polar had marked `product_price_id` as deprecated, and 0.4 removes it from the checkout structs. `CheckoutUpdate` no longer accepts it, so send `product_id` to change the product.

If you create checkout links with `product_id` or `product_price_id`, use `products` with a list of product IDs:

```elixir
PolarExpress.Services.CheckoutLinksService.create_checkout_link(client, %{
  payment_processor: "stripe",
  products: [product_id]
})
```

If you match on `LegacyRecurringProductPrice`, `LegacyRecurringProductPriceFixed`, or `LegacyRecurringProductPriceCustom`, match on the `ProductPrice` structs instead. The `prices` of checkouts, products and subscriptions no longer contain legacy prices.

## Update product code

If you pass `recurring_interval` or `recurring_interval_count` to `ProductsService.update_product/4`, remove them. Set the interval when you create the product.

## Update organization code

If you pass `details` to organization create or update, remove `about`, `customer_acquisition`, `future_annual_revenue`, `intended_use`, and `previous_annual_revenue`. The `details` parameter now takes `OrganizationDetailsInput`, which does not have them.

If you read or send organization feature settings, remove `member_model_enabled`. Also remove `compass_enabled`, `disputes_enabled`, `meter_cycling_enabled`, and `wallets_enabled` from `OrganizationFeatureSettings`.

If you show an organization's `name` or `slug`, read `display_name` instead. `name` and `slug` can now be `nil`.

If you read or send `socials`, remove it. Polar no longer collects social links.

If you read or send `embed_hosts`, use the embed host functions. Adding hosts keeps the existing ones:

```elixir
alias PolarExpress.Services.OrganizationsService

{:ok, list} = OrganizationsService.list_organization_embed_hosts(client, organization_id)
{:ok, _} = OrganizationsService.add_organization_embed_hosts(client, organization_id, %{hosts: ["example.com"]})
{:ok, _} = OrganizationsService.remove_organization_embed_host(client, organization_id, %{host: "old.example.com"})
```

## Check for removed modules

If your code names a module that 0.4 removed, remove it or use the replacement that the steps above give. The [changelog](../CHANGELOG.md) lists every removed module.

## Run your tests

Run your tests. Then try the calls that changed in the Polar sandbox:

```elixir
client = PolarExpress.client(token, server: :sandbox)
```

Check your logs for `404` responses, which mean that Polar does not accept the version that the client sends.
