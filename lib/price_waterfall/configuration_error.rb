# frozen_string_literal: true

module PriceWaterfall
  # Raised when configuration is invalid, e.g. an unknown rounding mode, a duplicate step name or a
  # first step that is not +base+. Pipelines raise it at define time; calling {Rounding.apply}
  # directly with a bad mode or +to:+ raises it at call time.
  class ConfigurationError < Error; end
end
