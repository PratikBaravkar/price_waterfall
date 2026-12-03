# Changelog

Notable changes to price_waterfall, newest first. Versions follow [Semantic Versioning](https://semver.org).

## [Unreleased]

### Added

- `documentation_uri` in the gem metadata, so the RubyGems page links to the API docs.
- README sections: when to use the gem and what it doesn't do (tax, currency conversion, carts),
  using it in Rails, and showing prices, including currencies with no minor unit or with three
  decimals.

## [0.1.1] - 2026-12-02

### Changed

- The gem description now covers loading rules as data (JSON, YAML or a database), validation
  and the registry, as well as the DSL.

## [0.1.0] - 2026-12-01

First release.

### Added

- Error classes: `PriceWaterfall::Error` (base), `ConfigurationError`, `InvalidAmount` and
  `StepError` (keeps the original exception as `#cause`). Every error raised by or inside a step
  carries the step's name in `#step`.
- `PriceWaterfall::Rounding.apply` / `.validate!` (returns the normalized mode): exact Rational rounding to a multiple
  of N cents with `half_up`, `bankers`, `ceiling` and `floor` modes. Rejects Float, String, nil and
  BigDecimal amounts with `InvalidAmount`.
- `PriceWaterfall::Rounding` accepts String mode names (`"half_up"`) as well as Symbols, matching
  the known names only; `Rounding.normalize_mode` does the lookup. `Rounding.rounder` checks a
  configuration once and returns a frozen `Rounding::Rounder` (`mode`, `to`, `#call`); a `Rounder`
  validates however it is built (`new`, `with`).
- Step classes under `PriceWaterfall::Steps`: `Base`, `Override`, `Percent`, `Surcharge`, `Amount`,
  `Tiered`, `Round` and `Custom` (callable or block). Each returns the new price and a trace note
  (`-460 (10%)`, `skipped (qty 4 below 10)`, `half_up to 5`), supports `condition:` / `skip_if:`,
  is frozen on creation, checks the price going in and coming out, and names itself in every error.
  Any exception raised by user code, including the gem's own errors, is wrapped in `StepError`.
  `Round` is named `:rounding` unless given a name (`Round.new(:pre_tax, mode: :floor)`), so a
  pipeline can round more than once; a name that is also a mode (`Round.new(:floor)`) needs an
  explicit `mode:`. `Base` can't be conditional. `Step`, `Callable` and `PercentageChange` are
  abstract and can't be built. Trace notes are frozen.
- Errors are handled at two boundaries: anything going wrong while a step is built comes out as
  `ConfigurationError`, and while it runs as `InvalidAmount` (or `StepError` for user code), always
  with the step's name. Arguments that don't fit a step (an unknown or missing keyword) raise
  `ConfigurationError` naming the step. Step names must not be blank. Tier minimums are parsed like
  quantities (`"+10"`, `10.0` work). A percentage change that rounds
  to 0 cents is recorded as skipped.
  `Tiered` accepts integer String and Symbol minimums (`"10"`, `:"10"`) as parsed JSON and YAML
  give them, and quantities may be numeric Strings (`"12"`); negative quantities are rejected.
- `condition:` / `skip_if:` accept only a callable `(item, ctx)`, `true` or `false`, so a typo such
  as `condition: :premium?` or `"false"` fails at build time instead of applying to everyone.
- Percentages for `Percent` and `Tiered` must be in `0..100`; `Surcharge` allows any
  non-negative percentage.
- Steps take a Ruby callable `(item, ctx)` or a literal value. Literals are checked and converted
  once when the step is built, and callables must accept `(item, ctx)`, checked against their
  required and optional parameters (`ConfigurationError`);
  values from callables are checked when the step runs (`InvalidAmount`, with a conversion hint for
  Float / BigDecimal / String prices).
- `Amount` caps the price at 0 when the discount is larger than the price; `cap: false` raises
  `InvalidAmount` instead. A capped discount on a price of 0 is skipped.
- `PriceWaterfall::Number`: exact parsing of Integer, Rational, Float (via its decimal form),
  BigDecimal and numeric Strings, shared by percentages and quantities.
- `PriceWaterfall::Percentage`: percentage parsing on top of `Number`, half-up share of a price, and trace formatting (long decimals
  are rounded to 6 places and marked with `~`).
- `PriceWaterfall::Resolver` (with `.check_arity!`) and `PriceWaterfall::Values::Literal`.
- Values described in data, with String or Symbol keys: `{ item: "qty" }`,
  `{ ctx: "customer.group" }`, `{ ctx: "price_list", key: { item: "sku" } }` (`Values::Path`, reads
  Hashes only, by keys they have, never their default value; the item or context itself must be a
  Hash or `nil`, otherwise `InvalidAmount`; lookup keys are also tried in their other String /
  Symbol form, including Integers) and `{ source: "name" }` for a
  callable registered in `sources:` (`Values::Source`). `{ value: ... }` passes a literal, including
  a Hash. Accepted anywhere a step takes a value; unknown keys are rejected.
- `PriceWaterfall::Registered`: one lookup for registered sources and operators; names must be
  Strings (with a valid encoding) or Symbols, and a name registered as both a String and a Symbol is rejected. `Base`
  rejects `operators:` and `clock:` as well as conditions and time windows. Path
  segments with spaces around them are rejected.
- Conditions described in data for `condition:` / `skip_if:` (`Conditions::Compiler`): `eq`,
  `not_eq`, `in`, `not_in`, `gt`, `gte`, `lt`, `lte`, `between`, `present`, `blank`, `all`, `any`,
  `not`, and operators registered in `operators:` (`op:` / `arg:`). Values are compared without type
  conversion; impossible comparisons are false. Ordering compares only numbers or Times, and a
  literal ordering operand must be a number or a `Time` (Strings are read as numbers or zoned
  ISO-8601 times; `nil` and `Date` are rejected); literal `between` bounds must be in order;
  `in` / `not_in` take an Array or a Set, and a missing list is empty; `between` needs exactly two
  bounds; a literal list is built once (a frozen Set for Strings, otherwise a frozen Array), and a
  list may also be a value description or a callable. Conditions and `key:` lookups
  nest at most 32 levels deep. Built-in conditions never raise for odd input (a comparison that
  raises is false). Errors from registered sources and operators, and from Ruby callables inside
  descriptions, are `StepError` (the original exception when called outside a step), while the
  gem's own code reports `InvalidAmount`. `condition:` rejects the gem's value resolvers but
  accepts compiled conditions. Errors name where they are
  (`condition.all[0]: unknown key "equals"`), including for callable conditions.
- Time windows: `starts_at:` / `ends_at:` on every step except `Base` (`TimeWindow`), ISO-8601 with
  a time and a zone (`Z`, `+05:30`, `+0530` or `+05`) or `Time` (`PriceWaterfall::Timestamp`); any other value, such as `false`, and dates that
  don't exist (`2026-02-30`) are rejected. "Now" is the `now:` argument of the call, which must be a
  `Time` (a String raises), otherwise `clock:` (default `Time.now`, checked
  even without a window). Skip notes
  `skipped (not active: starts ...)` / `skipped (expired ...)`.
- README sections for steps, value sources, conditions in data and time windows; every README
  example is run by the spec suite.
- `PriceWaterfall::Entry` (one step of a trace: `step`, `before`, `after`, `delta`, `note`) and
  `PriceWaterfall::Result` (`cents`, frozen `entries`, `version`, `explain`, `to_h`). Both are
  frozen, validated (whole non-negative cents; entries must follow on from each other; `version`
  is a String or nil) and compare by value. `explain` writes one line per step with names aligned
  and prices right-aligned; `to_h` is ready to store as JSON.
- Skipped data conditions say why in the note, always as a true fact:
  `skipped (condition: item.qty 4 < 10)`,
  `skipped (condition: item.qty "12" can't be compared with 10)`, `item.qty is missing`,
  `skipped (skip_if: item.net_price true is present)`. `not` passes its inner fact through; a
  failed `any` joins its branches' facts with "and", capped at three plus a count. A missing
  operand is named (`ctx.min_qty is missing`), and every side when more than one is
  missing (`item.coupon and ctx.used are missing`, `item.qty and ctx.lo are missing`). Numbers are
  written as decimals (`item.qty 4 < 12.5`, not `(25/2)`), and times, including an object that
  says it is a Time (`ActiveSupport::TimeWithZone`), in ISO-8601 like time window notes. `all`
  and `any` need at least one condition however they are built. The reason is worked out only on the skip path; if
  it disagrees with the decision (a changing source), fails, or the condition is a callable, the
  note is just `skipped (condition)` or `skipped (skip_if)`, so writing a note never stops pricing. Values are shortened
  (each list entry on its own, so the count of the rest always shows), nested lists are written
  as `[...]`, Hashes show only their size, objects other than simple values show only their class
  (`#<User>`), and anything that can't be written safely is `#<unprintable>`. `explain` escapes
  control characters, line separators and every invisible format character (bidirectional
  controls, zero-width spaces, tag characters such as `\u{E0041}`) except the zero-width joiner,
  non-joiner and soft hyphen, in notes and names (backslashes are kept, so values in condition
  reasons aren't escaped twice). It converts both to
  UTF-8 first, so mixed encodings, or one Ruby can't convert, can't make it raise. Numbers of
  more than 36 digits are written approximately, in the same form whatever their type
  (`BigDecimal("1e1000000")` in item data as `~1e1000000`, `10**50` as `~1.0e+50`, a negative
  one as `~-1e300000`), in condition reasons and `Tiered` notes alike, so a huge value can't
  make a note slow and a long one isn't cut short.
- `Entry.new` accepts the `delta` that `to_h` writes and checks it; `Entry.from_h` and
  `Result.from_h` read stored results back (Symbol or String keys), keeping step names, notes and `version` in UTF-8 so `to_h` can
  always be written as JSON, and checking `cents` and each `delta` (Integers)
  against the entries. Every problem with a stored row, including a bad `version`, raises
  `InvalidAmount` naming the entry (`result.entries[3]: ...`). Errors about results, entries,
  step names, prices and data keys shorten the values they show, as notes do. A missing value or
  argument of a registered operator, or a missing bound of `between`, is named
  (`ctx.lo is missing`). `Group#conditions` and `Negation#condition` return the conditions as given.
- Step names (in steps and entries) follow one rule, so a step and its entries share a name:
  they are converted to UTF-8 (binary text is read as UTF-8 bytes; a name that can't be
  converted is rejected) and then must not contain control characters such as line breaks, or be only whitespace, Unicode included
  (`PriceWaterfall::StepName`). `all`, `any` and `not` accept plain callable children, run as
  user code. Conditions return real booleans.
- Numbers parsed from a BigDecimal or a numeric String (percentages, `Tiered` quantities and
  minimums, numbers in data conditions) may have at most 1000 digits, counted as the number is
  written out in decimal (`1e999` and `1e-1000` have 1000; signs, spaces and the decimal point
  don't count, while a String's leading zeros do); a longer one is rejected with `InvalidAmount` before it is converted, so a huge
  value in request data (`BigDecimal("1e100000000")`) can't hold up pricing. A String that is not
  a number is written in short in the error.
- `PriceWaterfall.define` and `PriceWaterfall::Pipeline`: a DSL with one method per step type
  (`base`, `override`, `percent`, `surcharge`, `amount`, `tiered`, `step`, `rounding`), `if:` /
  `unless:` for conditions, and shared `sources:`, `operators:` and `clock:` for every step,
  checked once even if no step uses them; a step's own `sources:` / `operators:` are added to the
  shared ones, and a step's own `clock:`, `sources:` or `operators:` set to `nil` keeps the
  shared one. `base :msrp do ... end` names the base. A block with any parameters keeps the
  caller's `self`. Every mistake in a DSL call (a missing value, an unknown keyword, tiers or a
  value description without braces, a wrong number of arguments, a rounding mode given twice, a
  block given to `tiered` or `rounding`, a define block that can't take the builder as its first parameter) raises `ConfigurationError`
  naming the step, with a hint where Ruby read a Hash argument as keywords. The
  pipeline is checked when defined (a base first and only there, unique step names, the name
  `:rounding` kept for the rounding step, which must be last), frozen, and
  `call(item, ctx)` returns a `Result` with its `version`. `Pipeline.new(steps, version:)` builds
  one from steps directly.
- Error messages write the values they show as trace notes do (`Reason.show`): briefly, a Hash
  by its size, other objects by class, numbers as decimals (`got 100.5`, not `got (201/2)`), so a
  large or personal value in a config or in request data isn't written out in full. A value or
  condition that names none, or several, of `item`, `ctx`, `source` and `value` lists the ones it
  found (`got item, ctx`, `got none`). An unknown or missing keyword names the step as it would
  be built, in UTF-8, so `error.step` matches the step's name. A number too big for a Float is
  written as the power of ten nearest it, the same for a BigDecimal as for an Integer or Rational.
- "Now" is an argument: `pipeline.call(item, ctx, now:)` and `step.call(cents, item, ctx, now:)`.
  The context is no longer read for it, so request data can't move the clock. A pipeline call
  reads "now" once (the argument, or each clock asked once), so every step sees the same moment
  and two promotions ending at midnight agree on which side of it a quote is.
- Registered sources and operators run once per step for the same inputs (compared by identity),
  so a skipped step's note doesn't call them again; the next step calls them afresh, so it sees a
  change an earlier step made to the item or context. A Ruby callable inside a description is
  still called again for a note.
- `define(hide_values: true)` / `Pipeline.new(steps, hide_values: true)` writes condition reasons
  without the values read (`item.qty < ctx.min_qty`), for stored results that must not hold
  customer data; values written in the rules still show, and step notes keep the prices,
  percentages and quantities they apply. A step called with its own `now:` inside a pipeline
  keeps the setting. A list operand is named by its entries (`[ctx.lo, 9]`).
- `Entry#skipped?` (stored by `to_h` as `skipped`, `false` when a stored row has none): whether
  the step left the price as it was because it didn't apply, by its time window, condition or
  `skip_if`, or with nothing to apply (no value, a share that rounds to 0 cents, an override with
  no price). Recorded by the step, so callers don't read notes to find skipped steps. An entry
  can't be skipped and change the price.
- Rules as data: `PriceWaterfall.load(config, registry:, clock:, hide_values:)` builds a frozen
  `Pipeline` from a Hash with `version` and `steps` (from JSON, YAML or a database; String or
  Symbol keys). Each step entry names a built-in `type` (`base`, `override`, `percent`,
  `surcharge`, `amount`, `tiered`, `rounding`) or a registered one, and goes through the same
  `Builder` methods as the DSL, so both apply the same checks and give the same results.
- `PriceWaterfall.validate(config, registry:)` lists every problem as `{ path:, message: }`
  (`steps[3].if.all[0]`, `steps[2].type`), empty when the config is valid; `load` raises the first
  as a `ConfigurationError` naming its path and step. It checks the config's shape, known types and
  keys, required keys, each step as `define` would, and the order (a base first and only there,
  unique names, the rounding step last), each with the path of the step at fault.
- `PriceWaterfall::Registry`: custom step types (`step(name) { |cents, item, ctx, params| ... }`,
  the entry's other keys passed as frozen `params`), value sources and operators, registered by
  name for data to use. Names that are built in or registered twice are rejected; a registry is
  frozen once a pipeline is built from it. `define(registry:)` adds its sources and operators.
