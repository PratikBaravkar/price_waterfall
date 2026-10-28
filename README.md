# PriceWaterfall

> **Work in progress — not yet released.** The API below is the planned v0.1 design and may change.

A Ruby gem for layered, explainable price calculation. **Every price explains itself.**

Prices in B2B and e-commerce apps pass through many layers: list price, price lists,
customer-group discounts, volume tiers, rounding. When a line comes out wrong, nobody can
quickly answer *"why is this line $41.40?"*. PriceWaterfall runs those layers as an explicit,
ordered pipeline and returns the final price in integer cents together with a step-by-step trace.

```ruby
pricing = PriceWaterfall.define do
  base { |item, _ctx| item[:list_price_cents] }
  override :price_list, ->(item, ctx) { ctx.dig(:price_list, item[:sku]) }
  percent  :customer_tier, ->(_item, ctx) { ctx[:tier_discount] }
  tiered   :volume, { 10 => 5, 50 => 10 }, quantity: ->(item, _ctx) { item[:qty] }
  rounding :half_up, to: 5
end

result = pricing.call({ list_price_cents: 4599, qty: 4 }, { tier_discount: 10 })
result.cents    # => 4140
result.explain
# base               4599  base
# price_list         4599  no override
# customer_tier      4139  -460 (10%)
# volume             4139  skipped (qty 4 below 10)
# rounding           4140  half_up to 5
```

## Design rules

- Pure Ruby, no runtime dependencies; works with or without Rails.
- Integer cents only — no floats for money.
- Explicit, ordered steps; skipped steps still appear in the trace.
- Immutable results.

Supported Rubies: 3.2 and newer.

## Development

After checking out the repo, run `bin/setup` to install dependencies, then `bundle exec rake`
to run the specs and RuboCop. `bin/console` gives an interactive prompt.

## License

Available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).
