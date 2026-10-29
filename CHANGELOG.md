## [Unreleased]

### Added

- Error classes: `PriceWaterfall::Error` (base), `ConfigurationError`, `InvalidAmount` and
  `StepError` (exposes the failing `#step` and the original exception as `#cause`).
- `PriceWaterfall::Rounding.apply` / `.validate!`: exact Rational rounding to a multiple
  of N cents with `half_up`, `bankers`, `ceiling` and `floor` modes. Rejects Float, String, nil and
  BigDecimal amounts with `InvalidAmount`.
- `PriceWaterfall::Rounding` accepts String mode names (`"half_up"`) as well as Symbols, matching
  the known names only; `Rounding.normalize_mode` does the lookup.
- Step classes under `PriceWaterfall::Steps`: `Base`, `Override`, `Percent`, `Surcharge`, `Amount`,
  `Tiered`, `Round` and `Custom` (callable or block). Each returns the new price and a trace note
  (`-460 (10%)`, `skipped (qty 4 below 10)`, `half_up to 5`), supports `condition:` / `skip_if:`,
  is frozen on creation, checks the price going in and coming out, and names itself in every error.
  Only exceptions from user code are wrapped in `StepError`.
- Steps take a Ruby callable `(item, ctx)` or a literal value. Literals are checked and converted
  once when the step is built, and callables must accept `(item, ctx)` (`ConfigurationError`);
  values from callables are checked when the step runs (`InvalidAmount`, with a conversion hint for
  Float / BigDecimal / String prices).
- `Amount` caps the price at 0 when the discount is larger than the price; `cap: false` raises
  `InvalidAmount` instead.
- `PriceWaterfall::Percentage`: exact percentage parsing (Integer, Rational, Float via its decimal
  form, BigDecimal, numeric String), half-up share of a price, and trace formatting.
- `PriceWaterfall::Resolver` (with `.check_arity!`) and `PriceWaterfall::Values::Literal`.
