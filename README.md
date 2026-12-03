# PriceWaterfall

[![Gem Version](https://img.shields.io/gem/v/price_waterfall)](https://rubygems.org/gems/price_waterfall)
[![CI](https://github.com/PratikBaravkar/price_waterfall/actions/workflows/main.yml/badge.svg?branch=main)](https://github.com/PratikBaravkar/price_waterfall/actions/workflows/main.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE.txt)

A Ruby gem for layered, explainable price calculation in integer cents. **Every price explains itself.**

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

## Contents

- [Installation](#installation) · [Design rules](#design-rules) · [When to use it](#when-to-use-it)
- [Pipelines](#pipelines): define the steps in Ruby
- [Rules as data](#rules-as-data): load them from JSON, YAML or a database, and
  [check them before saving](#checking-before-saving)
- [Results and explain](#results-and-explain): the trace, `to_h` for audit trails
- [Using it in Rails](#using-it-in-rails) · [Showing prices](#showing-prices): cents to display, other currencies
- Reference: [Steps](#steps), [Value sources](#value-sources), [Conditions in data](#conditions-in-data),
  [Time windows](#time-windows)
- [Security](#security) · [Versioning](#versioning) · [Contributing](#contributing)

## Installation

Add it to your app's Gemfile:

```bash
bundle add price_waterfall
```

Or install it on its own, without Bundler:

```bash
gem install price_waterfall
```

```ruby
require "price_waterfall"
```

It has no runtime dependencies and needs Ruby 3.2 or newer (CI tests 3.2, 3.3, 3.4 and 4.0).
Rails is not required.

This README is the guide; the API reference for every public class and method is on
[rubydoc.info](https://rubydoc.info/gems/price_waterfall).

## Design rules

- Pure Ruby, no runtime dependencies; works with or without Rails.
- Integer cents only — no floats for money.
- Explicit, ordered steps; skipped steps still appear in the trace.
- Immutable results.

## When to use it

Use it when a price passes through several rules and someone will ask how it got there: B2B price
lists, customer-group discounts, volume tiers, dated sales, or rules that admins change without a
deploy.

- **Compared with hand-written `BigDecimal` code**, the maths is the same kind of exact, but the
  order of the rules is explicit, every skipped rule says why, rules can live in a database and be
  checked before they're saved, and each price records the version of the rules that made it.
  For one fixed discount, plain code is simpler.
- **Compared with money gems** such as [money](https://github.com/RubyMoney/money): they represent
  and format amounts and convert between currencies; this gem decides what the amount is. They work
  well together: price with this gem, then wrap `result.cents` for display (see
  [Showing prices](#showing-prices)).

What it does **not** do:

- **Tax.** Tax rules depend on where and to whom you sell; work tax out after the price, or with
  a tax service. A rounding step can round before tax (`rounding :floor, name: :pre_tax`).
- **Currency conversion or multi-currency prices.** A pipeline works in one currency's smallest
  unit. For several currencies, keep a pipeline (or a rule set) per currency.
- **Carts and orders.** It prices one unit of one item; line totals, cart-wide discounts, coupons
  and shipping stay in your app.
- **Formatting.** It returns integer cents; how they're shown is up to you.

## Pipelines

`PriceWaterfall.define` builds a pipeline from a small DSL, one method per step type, in the order
the steps run. It checks everything once and returns a frozen `PriceWaterfall::Pipeline`, so define
it once (a constant is fine) and share it across threads; `call(item, ctx)` prices one item and
returns a [`Result`](#results-and-explain). `call(item, ctx, now: time)` prices it as of `time`
for [time windows](#time-windows); otherwise the clock is asked once for the whole call.

```ruby
pricing = PriceWaterfall.define(version: "2026-11-05") do
  base { |item, _ctx| item[:list_price_cents] }
  override :contract, { ctx: "contract_prices", key: { item: "sku" } }
  percent  :customer_tier, { ctx: "tier_discount" }, unless: { item: "net_price", eq: true }
  amount   :loyalty, ->(_item, ctx) { ctx[:loyalty_off_cents] }
  tiered   :volume, { 10 => 5, 50 => 10 }, quantity: { item: "qty" }
  step(:min_margin) { |cents, item, _ctx| [[cents, item[:cost_cents]].max, "floor at cost"] }
  rounding :half_up, to: 5
end

item = { sku: "TEE-1", list_price_cents: 4599, cost_cents: 2000, qty: 60 }
result = pricing.call(item, { tier_discount: 10, loyalty_off_cents: 200 })
result.cents   # => 3545
result.version # => "2026-11-05"
pricing.names  # => [:base, :contract, :customer_tier, :loyalty, :volume, :min_margin, :rounding]
```

| DSL | Step | |
|---|---|---|
| `base value` or `base { \|item, ctx\| ... }` | `Base` | named `:base` unless given a name: `base :msrp do ... end` or `name: :msrp` |
| `override name, value` | `Override` | |
| `percent name, value` / `surcharge name, value` | `Percent` / `Surcharge` | |
| `amount name, value` | `Amount` | caps at 0; `cap: false` raises instead |
| `tiered name, { tiers }, quantity: value` | `Tiered` | the tiers need braces, or Ruby reads them as keywords (so does a value description: `percent :p, { ctx: "pct" }`) |
| `step(name) { \|cents, item, ctx\| ... }` | `Custom` | returns `[new_cents, note]` |
| `rounding mode, to: n` | `Round` | named `:rounding` unless given `name:` |

- **Values** are anything a step takes: a literal, a callable `(item, ctx)`, a block, or a
  [value description](#value-sources).
- **`if:` / `unless:`** take the same forms as a step's `condition:` / `skip_if:`: a callable,
  a [data condition](#conditions-in-data), `true` or `false`. `starts_at:` and `ends_at:` limit a
  step to a [time window](#time-windows).
- **`hide_values: true`** writes condition reasons without the values they read, for results you
  store (see [Conditions in data](#conditions-in-data)).
- **Shared settings**: `define(sources:, operators:, clock:)` passes them to every step, so data
  inputs and conditions can name your sources and operators. A step's own `sources:` or
  `operators:` are added to the shared ones, replacing any with the same name; a step's own
  `clock:` replaces the shared clock. A step's own `clock:`, `sources:` or `operators:` set to
  `nil` keeps the shared one, so settings passed along (`clock: opts[:clock]`) can be `nil`.
- **A block with a parameter keeps your `self`**, so your own methods and instance variables work
  inside it:

  ```ruby
  class Pricing
    def pipeline = PriceWaterfall.define { |p| p.base(1000) && p.percent(:promo, promo_pct) }
    def promo_pct = 10
  end
  Pricing.new.pipeline.call({}).cents # => 900
  ```

- **Checked when defined**, as `PriceWaterfall::ConfigurationError`: the first step is a base, and
  only the first; step names are unique; the name `:rounding` is kept for the rounding step, which
  is last (name an earlier one: `rounding :floor, name: :pre_tax`); the shared settings; each
  step's own checks; and each DSL call, so a forgotten value or a mistyped keyword names the step.

```ruby
PriceWaterfall.define { percent :promo, 10 } # raises PriceWaterfall::ConfigurationError
PriceWaterfall.define { base(100) && percent(:promo) } # raises PriceWaterfall::ConfigurationError
```

## Rules as data

Discount rules change more often than code is deployed, so a whole pipeline can also be written as
data and loaded at run time: a Hash with `version` and `steps`, from a JSON file, a YAML file or a
database column. `PriceWaterfall.load` checks it and returns the same frozen `Pipeline` as
`define`. Parsing is up to you; keys may be Strings or Symbols.

```ruby
require "json"

config = JSON.parse(<<~JSON)
  { "version": "2026-11-01",
    "steps": [
      { "type": "base", "value": { "item": "list_price_cents" } },
      { "type": "percent", "name": "customer_tier", "value": { "ctx": "tier_discount" } },
      { "type": "percent", "name": "black_friday", "value": 20,
        "if": { "item": "category", "in": ["apparel", "shoes"] },
        "starts_at": "2026-11-27T00:00:00Z", "ends_at": "2026-12-01T00:00:00Z" },
      { "type": "tiered", "name": "volume", "tiers": { "10": 5, "50": 10 }, "quantity": { "item": "qty" } },
      { "type": "min_margin", "margin_cents": 100 },
      { "type": "rounding", "mode": "half_up", "to": 5 } ] }
JSON

registry = PriceWaterfall::Registry.new
registry.step(:min_margin) do |cents, item, _ctx, params|
  [[cents, item[:cost_cents] + params[:margin_cents]].max, "floor at cost + #{params[:margin_cents]}"]
end

pricing = PriceWaterfall.load(config, registry:)
item = { list_price_cents: 4599, category: "shoes", qty: 12, cost_cents: 3100 }
result = pricing.call(item, { tier_discount: 10 }, now: Time.utc(2026, 11, 28))
result.cents                 # => 3200
result.entries[-2].note      # => "floor at cost + 100"
result.version               # => "2026-11-01"
```

| `type` | Keys besides `type` |
|---|---|
| `base` | `value`; `name` (default `base`) |
| `override`, `percent`, `surcharge` | `name`, `value` |
| `amount` | `name`, `value`; `cap` (default `true`) |
| `tiered` | `name`, `tiers`, `quantity` |
| `rounding` | `mode` (default `half_up`), `to` (default `1`); `name` (default `rounding`) |
| a registered step | `name` (default its type); any other keys are its `params` |

- **Every step but `base`** also takes `if`, `unless`, `starts_at` and `ends_at`, written as in
  [conditions in data](#conditions-in-data) and [time windows](#time-windows). Values are
  [value sources](#value-sources) or literals.
- **A `Registry`** holds what data may use beyond the built-ins: step types
  (`step(name) { |cents, item, ctx, params| ... }`, returning `[new_cents, note]`), value sources
  (`source(name) { |item, ctx| ... }`) and operators (`operator(name) { |value, arg| ... }`). A
  custom step's other keys are its `params`, a frozen Hash with Symbol keys. Pass the registry to
  `load` (or `define(registry:)`); there is no global one, so apps, tenants and tests can't affect
  each other. A name that is built in or registered twice is rejected, and a registry is frozen
  once a pipeline is built from it.
- **Data can't run code.** A config can only name the built-in step types and what you
  registered in Ruby, so rules edited in an admin form can't call anything else.
- `load(config, registry:, clock:, hide_values:)` takes the same settings as `define`.

### Checking before saving

`PriceWaterfall.validate` checks a config without building it and lists **every** problem with
where it is, for an admin form that checks a change before saving it. It returns `[]` for a valid
config. `load` raises the first as a `ConfigurationError` (`steps[1].if.all[0]: unknown key ...`).

```ruby
problems = PriceWaterfall.validate(
  { "steps" => [{ "type" => "base", "value" => { "item" => "price" } },
                { "type" => "percent", "name" => "promo", "value" => 10, "if" => { "ctx" => "channel", "equals" => "b2b" } },
                { "type" => "percent", "name" => "vip", "vlaue" => 5 },
                { "type" => "percnt", "name" => "x" }] }
)
problems.map { |problem| problem[:path] } # => ["steps[1].if", "steps[2]", "steps[3].type"]
problems[2][:message]
# => "unknown step type \"percnt\" (expected one of: base, override, percent, surcharge, amount, tiered, rounding)"
```

Checks cover every rule `define` applies: known types and keys (a typo such as `vlaue` is
caught), required keys, valid values, conditions and times, a base first and only there, unique
names, and the rounding step last. Each step reports its first problem. Values read from the item
or context are still checked when pricing, as for any pipeline.

### Storing rules and previewing changes

A typical admin flow keeps each rule set in a database row (a JSON column), checks a change
before saving it, and previews it on sample items before it goes live:

```ruby
draft = { id: 42, config: { "steps" => [{ "type" => "base", "value" => { "item" => "price" } },
                                        { "type" => "percent", "name" => "black_friday", "value" => 20,
                                          "starts_at" => "2026-11-27T00:00:00Z" }] } }

# 1. Check before saving; show any problems next to the fields their paths name.
PriceWaterfall.validate(draft[:config]) # => []

# 2. Preview: price a sample item with the draft, as of the day the sale starts.
preview = PriceWaterfall.load(draft[:config].merge("version" => "rule-set-#{draft[:id]}"))
sample = preview.call({ price: 1000 }, {}, now: Time.utc(2026, 11, 27))
sample.cents   # => 800
sample.version # => "rule-set-42"
```

- **Load once per saved version**, not on every call: keep the pipeline in a constant or a cache
  keyed by the row and its version. A pipeline is frozen and safe to share across threads.
- **Stamp the version** (a row id, a date, a git sha), so every stored price can be traced back to
  the exact rules that produced it (`result.version`).

## Results and explain

Every price comes back as a `PriceWaterfall::Result`: the final `cents`, one `Entry` per step
(name, price before and after, the change, the note, and whether it was skipped), and the
`version` of the rules that
produced it. A [pipeline](#pipelines) builds it for you; it can also be built from entries directly:

```ruby
entry = ->(step, before, after, note, skipped = false) { PriceWaterfall::Entry.new(step:, before:, after:, note:, skipped:) }
result = PriceWaterfall::Result.new(
  entries: [entry.(:base, 0, 4599, "base"),
            entry.(:customer_tier, 4599, 4139, "-460 (10%)"),
            entry.(:volume, 4139, 4139, "skipped (condition: item.qty 4 < 10)", true),
            entry.(:rounding, 4139, 4140, "half_up to 5")],
  version: "2026-11-01"
)
result.cents                   # => 4140
result.entries[1].delta        # => -460
result.entries.select(&:skipped?).map(&:step) # => [:volume]
result.explain.lines.first     # => "base               4599  base\n"
result.to_h[:entries].first    # => { step: :base, before: 0, after: 4599, delta: 4599, note: "base", skipped: false }

require "json"
stored = JSON.generate(result.to_h)
PriceWaterfall::Result.from_h(JSON.parse(stored)) == result # => true
```

`puts result.explain` prints one line per step, names aligned and prices right-aligned:

```text
base               4599  base
customer_tier      4139  -460 (10%)
volume             4139  skipped (condition: item.qty 4 < 10)
rounding           4140  half_up to 5
```

- **`skipped?`** says a step left the price as it was because it didn't apply: outside its time
  window, by its condition or `skip_if`, or with nothing to apply (no value, a share that rounds to
  0 cents, an override with no price). Each step records it, so find the promotions a line didn't
  get with `entries.select(&:skipped?)` rather than by reading notes. A stored entry can't be
  skipped and change the price.
- **`version`** is any String your app chooses (a date, a git sha, a database row id), so a stored
  price can be traced back to the rules that made it.
- **`to_h`** gives `cents`, `version` and every entry as plain values, ready to store as JSON for an
  audit trail. **`Result.from_h`** reads it back (Symbol or String keys) and checks it: `cents` must
  match the entries and each `delta` must equal `after - before`, so a changed row is caught.
  Step names, notes and `version` are kept in UTF-8 (converted if needed), so `to_h` can always
  be written as JSON, and a step and its entries always share a name. Any problem with a stored
  row raises `InvalidAmount`, naming the entry (`result.entries[3]: ...`).
- **`explain` is safe to print.** Notes and names are written as UTF-8 whatever their encoding, and
  control characters, line separators and invisible format characters (text-direction controls,
  zero-width spaces, hidden tag characters) are escaped (`\n`, `\t`, `\e`, `\u202E`, `\u200B`,
  `\u{E0041}`), so each step stays on one line and a note can't colour, reorder or hide text in a
  terminal or log. Backslashes are kept, so values in condition reasons read as written; a note
  that contains the text `\n` looks like an escaped line break, but `to_h` keeps every note
  exactly as written. The zero-width joiner and non-joiner (needed by emoji
  and Indic scripts) and the soft hyphen are kept; flags built from tag characters (🏴 for
  Scotland) show their tags as escapes.
- **Entries must follow on**: each starts at the price the previous one ended at, so a trace can't
  be stitched together wrongly. Results and entries are frozen and compare by value.

## Using it in Rails

Nothing Rails-specific is needed. A common setup keeps each rule set in a JSON column, checks it
on save, and builds its pipeline once per version:

<!-- readme-spec: skip (needs Rails) -->
```ruby
# db/migrate/..._create_price_rule_sets.rb
create_table :price_rule_sets do |t|
  t.string :name, null: false
  t.json   :config, null: false # jsonb on PostgreSQL
  t.timestamps
end

# app/models/price_rule_set.rb
class PriceRuleSet < ApplicationRecord
  validate :config_is_valid

  # Built once per saved version and kept in memory: a pipeline is frozen and thread-safe, but
  # it holds Ruby code (procs), so it can't go in Redis or memcached.
  PIPELINES = Concurrent::Map.new

  def pipeline
    version = "#{name}@#{updated_at.to_i}"
    cached = PIPELINES[id]
    return cached if cached&.version == version

    PIPELINES[id] = PriceWaterfall.load(config.merge("version" => version), registry: PRICING_REGISTRY)
  end

  private

  # Every problem, with a path such as "steps[2].value", so a form can show it by the field.
  def config_is_valid
    PriceWaterfall.validate(config, registry: PRICING_REGISTRY).each do |problem|
      errors.add(:config, "#{problem[:path]}: #{problem[:message]}")
    end
  end
end

# config/initializers/price_waterfall.rb: custom steps, sources and operators, registered once.
PRICING_REGISTRY = PriceWaterfall::Registry.new.tap do |registry|
  registry.source(:contract_price) { |item, ctx| ctx.dig(:contracts, item[:sku]) }
end

# app/services/line_pricer.rb
class LinePricer
  def self.call(line, customer, rules: PriceRuleSet.find_by!(name: "default"))
    item = { sku: line.product.sku, price: line.product.price_cents, category: line.product.category,
             qty: line.quantity }
    # contract_prices: a Hash of SKU => agreed price in cents
    rules.pipeline.call(item, { customer: customer.group, contracts: customer.contract_prices })
  end
end
```

- **Pass plain values.** Give the pipeline Hashes of the attributes it needs, not models or
  `params`: a value it can't read as an integer raises `InvalidAmount` (see
  [Value sources](#value-sources)).
- **Store the trace** with the order line (`result.to_h` in a JSON column) to answer "why this
  price?" later, even after the rules change. `PriceWaterfall::Result.from_h` reads it back.
- **Show the problems** from `validate` next to the form fields, and preview a draft before saving,
  as in [Storing rules and previewing changes](#storing-rules-and-previewing-changes).

## Showing prices

A result is in integer cents. To show it, format it yourself or hand it to a money gem:

```ruby
def format_cents(cents, symbol: "$") = format("%s%d.%02d", symbol, cents / 100, cents % 100)

format_cents(4140)  # => "$41.40"
format_cents(5)     # => "$0.05"
```

<!-- readme-spec: skip (needs the money gem) -->
```ruby
Money.from_cents(result.cents, "USD").format # => "$41.40"
helpers.number_to_currency(BigDecimal(result.cents) / 100) # in Rails views
```

Divide by 100 only for display, never to keep calculating.

**Other currencies.** "Cents" means the currency's smallest unit, and every amount in the rules
(a fixed discount, `rounding to:`) is in that unit too. Percentages don't depend on it.

- **No minor unit** (Japanese yen, Korean won): use whole units. `1500` is ¥1,500, and a fixed
  discount of `100` is ¥100.
- **Three decimals** (Kuwaiti dinar, Bahraini dinar): use thousandths. `12_345` is 12.345 KWD;
  `rounding :half_up, to: 5` rounds to 0.005.
- **Several currencies:** amounts in rules only make sense in one currency, so keep a pipeline
  (or a rule set) per currency and pass prices in that currency.

## Steps

A pipeline is an ordered list of steps. Each step takes the running price in integer cents and
returns the new price and a note for the trace. [Pipelines](#pipelines) build and run them for you;
the step classes below are what they're made of, and can also be used on their own.

| Step | What it does | Trace notes |
|---|---|---|
| `Base` | Starting price; first in every pipeline, never conditional | `base` |
| `Override` | Replaces the price when its value isn't `nil` (price lists, contract prices) | `override (was 4599)`, `no override` |
| `Percent` | Percentage discount, 0–100 | `-460 (10%)` |
| `Surcharge` | Percentage increase, 0 or more | `+230 (5%)` |
| `Amount` | Fixed discount in cents | `-500 (fixed)` |
| `Tiered` | Percentage discount picked by quantity | `-350 (10% at qty >= 50)`, `skipped (qty 4 below 10)` |
| `Round` | Rounds to a multiple of N cents | `half_up to 5` |
| `Custom` | Your own logic, as a block or callable | the note you return |

Every step answers `call(cents, item, ctx)` with `[new_cents, note]`:

```ruby
steps = PriceWaterfall::Steps

steps::Base.new(:base, ->(item, _ctx) { item[:list_price_cents] }).call(0, { list_price_cents: 4599 }, {}) # => [4599, "base"]
steps::Percent.new(:customer_tier, 10).call(4599, {}, {})  # => [4139, "-460 (10%)"]
steps::Surcharge.new(:small_order, 5).call(4599, {}, {})   # => [4829, "+230 (5%)"]
steps::Amount.new(:loyalty, 500).call(4000, {}, {})        # => [3500, "-500 (fixed)"]
steps::Round.new(mode: :half_up, to: 5).call(4139, {}, {}) # => [4140, "half_up to 5"]

volume = steps::Tiered.new(:volume, { 10 => 5, 50 => 10 }, quantity: ->(item, _ctx) { item[:qty] })
volume.call(3500, { qty: 60 }, {}) # => [3150, "-350 (10% at qty >= 50)"]
volume.call(3500, { qty: 4 }, {})  # => [3500, "skipped (qty 4 below 10)"]

floor = steps::Custom.new(:min_margin) { |cents, item, _ctx| [[cents, item[:cost_cents]].max, "floor at cost"] }
floor.call(1000, { cost_cents: 1200 }, {}) # => [1200, "floor at cost"]
```

### Inputs

A step's value (the price, percentage, amount or quantity) can be:

- a literal: `Percent.new(:promo, 10)`, `"12.5"`, `Rational(1, 3)`;
- a callable taking `(item, ctx)`: `->(_item, ctx) { ctx[:tier_discount] }`;
- a value described in data, such as `{ ctx: "tier_discount" }` (see [Value sources](#value-sources)).

Literals are checked once, when the step is built. Values from callables and data are checked every
time the step runs. A `nil` or zero value skips the step (`skipped (no percentage)`,
`skipped (no amount)`), and an `Override` that gets `nil` leaves the price alone.

### Semantics

- **Integer cents in and out.** A Float, BigDecimal or String price is rejected, with a hint to
  convert it first (`45.99 -> 4599`). "Cents" means your currency's smallest unit (cents, pence,
  paise); for a currency without one, such as yen, use whole units.
- **Prices are per unit.** A pipeline prices one unit of an item; multiply by the quantity yourself
  for a line total. `Tiered` reads a quantity only to pick its tier.
- **Exact percentages.** All maths uses `Rational`; a Float percentage is read through its decimal
  form, so `12.5` is exactly 12.5%. A percentage share is rounded half up to whole cents before
  it's applied, and a share that rounds to 0 cents is skipped (`skipped (1% rounds to 0)`).
- **Discounts compound** in step order: each step works on the price left by the one before.
- **No negative prices.** `Amount` caps the price at 0 by default
  (`-300 (fixed 500, capped at price)`); pass `cap: false` to raise instead.
- **Rounding modes** are `half_up`, `bankers`, `ceiling` and `floor`, as Symbols or Strings. A
  rounding step is named `:rounding` unless you name it, so a pipeline can round more than once:
  `Round.new(:pre_tax, mode: :floor)`.
- **Steps are frozen** once built, so one definition can be shared across threads.

### Conditions

Every step except `Base` takes `condition:` (run only when true) and `skip_if:` (skip when true).
Each is a callable `(item, ctx)`, a condition described in data (see [Conditions in data](#conditions-in-data)),
`true` or `false`. Anything else, such as a mistyped `:premium?` or the String `"false"`, is
rejected when the step is built, so a typo can't apply a discount to everyone.

```ruby
promo = PriceWaterfall::Steps::Percent.new(:promo, 10, skip_if: ->(item, _ctx) { item[:net_price] })
promo.call(1000, { net_price: true }, {}) # => [1000, "skipped (skip_if)"]
```

### Errors

Every error is a `PriceWaterfall::Error` and names the step, in the message and in `#step`:

| Error | When |
|---|---|
| `ConfigurationError` | A step is built with something invalid: a percentage of 150, an unknown rounding mode, a callable taking the wrong arguments, a malformed condition |
| `InvalidAmount` | A value at run time isn't allowed: a Float price, a negative quantity, a price that would go below 0 with `cap: false`, an item or context that isn't a Hash when a data path reads it; also any unexpected error in the gem's own code |
| `StepError` | Your code (a callable, block, registered source or operator) raised; the original exception is its `cause`. Paths and conditions described in data are the gem's code, so they never cause a `StepError` |

```ruby
PriceWaterfall::Steps::Percent.new(:promo, 150) # raises PriceWaterfall::ConfigurationError
```

## Value sources

Instead of a Ruby callable, a value can be described in data, so it can live in a JSON config or
a database column. Keys may be Strings or Symbols.

| Description | Reads |
|---|---|
| `{ "item": "qty" }` | `item[:qty]` |
| `{ "ctx": "customer.group" }` | `ctx[:customer][:group]` |
| `{ "ctx": "price_list", "key": { "item": "sku" } }` | `ctx[:price_list][item[:sku]]` |
| `{ "source": "contract_price" }` | a function you registered in Ruby |
| `{ "value": { "min": 1, "max": 5 } }` | the value itself, as it is |

```ruby
price_list = PriceWaterfall::Steps::Override.new(:price_list, { "ctx" => "price_list", "key" => { "item" => "sku" } })
price_list.call(4599, { sku: "TEE-1" }, { price_list: { "TEE-1" => 4000 } }) # => [4000, "override (was 4599)"]
price_list.call(4599, { sku: "CAP-9" }, { price_list: { "TEE-1" => 4000 } }) # => [4599, "no override"]

contract = PriceWaterfall::Steps::Override.new(:contract, { source: "contract_price" },
                                               sources: { contract_price: ->(item, ctx) { ctx.dig(:contracts, item[:sku]) } })
contract.call(4599, { sku: "TEE-1" }, { contracts: { "TEE-1" => 3900 } }) # => [3900, "override (was 4599)"]
```

- Paths only read Hashes, by key: never methods, so a config can't run code. Each segment is tried
  as a Symbol, then as a String, exactly as written: `"qty "` with a space is rejected.
- **The item and context must be Hashes** (or `nil`) for data paths. Anything else, such as a
  Struct or Rails' `ActionController::Parameters`, raises `InvalidAmount` rather than silently
  reading `nil`: pass a Hash you build, such as `record.attributes`. Values nested inside them that aren't
  Hashes just give `nil`.
- A lookup `key` is tried as it is, then in its other String / Symbol form, so `"TEE-1"`, `:TEE1`
  and `5` find `{ TEE1: ... }`, `{ "TEE1" => ... }` and `{ "5": ... }`. A key that can't be
  read (such as a String with broken encoding) just finds nothing. A String is never tried as a
  number: `"123"` does not find `{ 123 => ... }`, since values are never converted.
- Anything missing along the path gives `nil`, which skips the step (or means "no override"). A
  Hash's default value is never used, and a lookup `key` that is missing finds nothing. `key`
  lookups nest at most 32 levels deep.
- A Hash given as a value is read as a description, so wrap a literal Hash in `value`:

```ruby
PriceWaterfall::Resolver.build({ "value" => { "min" => 1 } }).call({}, {}) # => { "min" => 1 }
```

- A source is a callable `(item, ctx)` passed in `sources:`. Data can only name sources you
  registered, and an unknown name is rejected when the step is built, as is a name registered
  twice (`"vip"` and `:vip`).
- **Sources and operators run once per step.** Within a step, a source runs once for the item and
  context, and an operator once for each value and argument it is given, so writing a skipped
  step's note doesn't call them again. The next step calls them afresh and sees any change an
  earlier step made to the item or context. Keep them free of side effects all the same. A Ruby callable inside a description (such as a `key:` lambda) is called again to
  write a skipped step's note; if it then gives a different answer or raises, the step still
  skips, with the note `skipped (condition)` or `skipped (skip_if)`.

> **Build `item` and `ctx` yourself.** Data paths and conditions read whatever these Hashes
> contain, so never pass request params straight in (`ctx = params.to_h`): a customer could add
> `customer.group` or other keys a rule depends on. Copy in only the values you trust.

## Conditions in data

A condition reads a value (same forms as above) and tests it with one operator:

| Operator | Example |
|---|---|
| `eq`, `not_eq` | `{ "ctx": "channel", "eq": "wholesale" }` |
| `in`, `not_in` | `{ "item": "category", "in": ["apparel", "shoes"] }` |
| `gt`, `gte`, `lt`, `lte` | `{ "item": "qty", "gte": 10 }` |
| `between` (inclusive) | `{ "ctx": "order_total_cents", "between": [10000, 50000] }` |
| `present`, `blank` | `{ "ctx": "coupon_code", "present": true }` |
| `all`, `any`, `not` | `{ "any": [{ ... }, { ... }] }`, `{ "not": { ... } }` |
| registered operator | `{ "ctx": "customer", "op": "is_vip" }`, optionally with `"arg"` |

```ruby
black_friday = PriceWaterfall::Steps::Percent.new(
  :black_friday, 20,
  condition: { "all" => [{ "item" => "category", "in" => %w[apparel shoes] },
                         { "ctx" => "customer.group", "not_eq" => "staff" }] }
)
black_friday.call(1000, { category: "shoes" }, { customer: { group: "retail" } }) # => [800, "-200 (20%)"]
black_friday.call(1000, { category: "shoes" }, { customer: { group: "staff" } })
# => [1000, "skipped (condition: ctx.customer.group \"staff\" == \"staff\")"]
black_friday.call(1000, { category: "hats" }, { customer: { group: "retail" } })
# => [1000, "skipped (condition: item.category \"hats\" not in [\"apparel\", \"shoes\"])"]
```

- **Skipped steps say why.** The note is always a true fact: the test that did hold
  (`item.qty 4 < 10`), `can't be compared with` when the types don't fit
  (`item.qty "12" can't be compared with 10`), or `item.qty is missing`. `skip_if:` says what
  matched (`skipped (skip_if: item.net_price true is present)`). `all`, `any` and `not` pass these
  facts on: a failed `any` lists why each branch failed, joined with "and" (the first three, then
  a count). A Ruby callable condition can't say why, so its note is just `skipped (condition)` or
  `skipped (skip_if)`.
- **Notes contain values.** Only simple values are written (Strings, numbers, Symbols, Times,
  `true`, `false`, `nil`), cut to 40 characters. Numbers are written as decimals (`12.5`, as
  conditions parse them) and times in ISO-8601, like the other notes; a list shows its first three entries and a count,
  a Hash only its size, and any other object only its class (`#<User>`), never its attributes.
  Strings such as an email address can still appear. Treat `explain` as internal. If you store
  `to_h` (an audit trail) where customer data must not go, define the pipeline with
  `hide_values: true`: reasons then name what was read, not its value
  (`skipped (condition: ctx.customer.email is not staff "example.com")`,
  `item.qty < ctx.min_qty`); values written in the rules themselves still show. This covers
  condition reasons only: step notes keep the prices, percentages and quantities they apply
  (`-460 (10%)`, `skipped (qty 4 below 10)`), as they are the trace itself.

- **No type guessing.** Values are compared as they are: `"10"` is not `10`, and a comparison that
  can't be made (`nil >= 10`, `"12" >= 10`, or an object whose `==` raises) is false, never an
  error.
- **Ordering compares numbers or Times only.** `gt`, `gte`, `lt`, `lte` and `between` never order
  Strings, so `"9"` is not greater than `"10"`. A literal operand of these operators must be a
  number or a `Time`. A String is read as a number (`"gte": "10"` from a form) or, when it starts
  like a date, as a time with a zone (`"lt": "2026-01-01T00:00:00Z"`, same rules as
  [time windows](#time-windows)). Anything else (`"gte": "ten"`, `nil`, or a `Date`, which YAML
  gives for `2026-01-01`) is rejected when the step is built. The value it is compared with must then be a
  number or a `Time`; a String time in the context is never converted. `eq` keeps Strings as they
  are, so `"eq": "10"` does not match `10` even though `"gte": "10"` and `"lte": "10"` together do.
- **`between` bounds must be in order** (`[low, high]`) when both are written in the config.
- **`in` / `not_in` take an Array or a Set**, written in the config or read from the context. A
  missing list counts as empty, so `not_in` a missing
  exclusion list is true, the same as `not` with `in`.
- **Operands can be values too:** `{ "item": "qty", "gte": { "ctx": "min_qty" } }`.
- **Registered operators** are callables `(value, arg)` passed in `operators:`, such as
  `{ is_vip: ->(customer, _arg) { customer[:vip] } }`.
- **Conditions nest at most 32 levels deep** (`all`, `any`, `not`).
- **Mistakes are caught when the step is built**, with where they are:

```ruby
PriceWaterfall::Steps::Percent.new(:promo, 10, condition: { all: [{ ctx: "channel", equals: "b2b" }] })
# raises PriceWaterfall::ConfigurationError
# step :promo: condition.all[0]: unknown key "equals" (expected one of: item, ctx, key, source, eq, ...)
```

## Time windows

Any step except `Base` can be limited in time with `starts_at:` (inclusive) and `ends_at:`
(exclusive), as a `Time` or an ISO-8601 String **with a zone** (`Z`, `+05:30`, `+0530` or `+05`), so
"midnight" means the same moment on every server. A date alone (`"2026-11-27"`), a `DateTime` or
a date that doesn't exist (`"2026-02-30T00:00:00Z"`) is rejected. Outside the window the step is skipped:

```ruby
sale = PriceWaterfall::Steps::Percent.new(:black_friday, 20,
                                          starts_at: "2026-11-27T00:00:00Z", ends_at: "2026-12-01T00:00:00Z")
sale.call(1000, {}, {}, now: Time.utc(2026, 11, 28)) # => [800, "-200 (20%)"]
sale.call(1000, {}, {}, now: Time.utc(2026, 11, 1))  # => [1000, "skipped (not active: starts 2026-11-27T00:00:00Z)"]
sale.call(1000, {}, {}, now: Time.utc(2026, 12, 1))  # => [1000, "skipped (expired 2026-12-01T00:00:00Z)"]
```

"Now" is the `now:` given to the call (`pricing.call(item, ctx, now:)` for a
[pipeline](#pipelines)), so a preview or a test can price "as of" any moment. It must be a `Time`:
a String raises `InvalidAmount`. The context is never read for "now", so a customer can't move
the clock through request data; parse it yourself for a preview
(`now: Time.iso8601(params[:as_of])`, after checking the user may preview).
Otherwise it comes from `clock:` (a callable with no arguments), which defaults to `Time.now`.
`clock:` is checked even on a step without a window.

**One moment per call.** A pipeline reads "now" once for the whole call: every step sees the
moment given, or else each clock is asked once. Two promotions that end at midnight can't see
different sides of it, so a quote never gets half a bundle.

## Security

PriceWaterfall prices with whatever you give it, so a few rules keep customers from changing
their own prices:

- **Build `item` and `ctx` yourself.** Never pass request params straight in: data paths and
  conditions read whatever keys these Hashes hold. Copy in only values you trust. Data paths read
  Hashes only, by key, never methods ([value sources](#value-sources)).
- **Rules as data can't run code.** A config can name only the built-in step types and what you
  registered in Ruby ([rules as data](#rules-as-data)); there is no `eval`, `send` or method call
  by name. Validate a config before saving it.
- **The clock is an argument.** "Now" comes only from `now:` or your `clock:`, never from the
  context, so request data can't move a sale's dates ([time windows](#time-windows)).
- **Huge numbers are rejected early.** Numbers parsed from BigDecimals or Strings may have at most
  1000 digits, so a value in request data can't hold up pricing.
- **Traces can hold values.** Condition reasons show the values they read; use
  `hide_values: true` when storing results where customer data must not go
  ([conditions in data](#conditions-in-data)). `explain` escapes control and invisible characters,
  so a note can't hide or reorder text in a terminal or log.
- **Errors are typed.** Every error is a `PriceWaterfall::Error` naming the step; your own code's
  exceptions are wrapped in `StepError` with the original as `cause` ([errors](#errors)).

## Versioning

PriceWaterfall follows [Semantic Versioning](https://semver.org). Until 1.0, a minor release
(0.1 → 0.2) may change the public API; patch releases (0.1.0 → 0.1.1) only fix bugs. Pin the
minor version (`gem "price_waterfall", "~> 0.1.0"`) and read the
[changelog](CHANGELOG.md) before upgrading. Every change is listed there.

## Contributing

Bug reports and pull requests are welcome on
[GitHub](https://github.com/PratikBaravkar/price_waterfall/issues). For a new feature or a
change to existing behaviour, please open an issue first so we can agree on the design.

After checking out the repo, run `bin/setup` to install dependencies, then `bundle exec rake`
to run the specs and RuboCop. `bin/console` gives an interactive prompt.

A pull request needs:

- **Specs for the change.** `bundle exec rake` fails below 100% line and branch coverage.
- **A clean RuboCop run**, without disabling cops in `lib/`.
- **Working README examples.** Every Ruby example in this README runs as a spec
  (`spec/readme_examples_spec.rb`); add `# => value` to show and check a result.
- **A changelog entry** for anything users will notice, under an `## [Unreleased]` heading at the
  top of [CHANGELOG.md](CHANGELOG.md) (add the heading if it isn't there).

CI runs the suite on Ruby 3.2, 3.3, 3.4 and 4.0.

## License

Available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).
