## [Unreleased]

### Added

- Error classes: `PriceWaterfall::Error` (base), `ConfigurationError`, `InvalidAmount` and
  `StepError` (exposes the failing `#step` and the original exception as `#cause`).
- `PriceWaterfall::Rounding.apply` / `.validate!`: exact Rational rounding to the nearest multiple
  of N cents with `half_up`, `bankers`, `ceiling` and `floor` modes. Rejects Float, String, nil and
  BigDecimal amounts with `InvalidAmount`.
