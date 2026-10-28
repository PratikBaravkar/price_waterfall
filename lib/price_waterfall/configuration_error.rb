# frozen_string_literal: true

module PriceWaterfall
  # Raised at define time when a pipeline is set up incorrectly, e.g. an unknown rounding mode,
  # a duplicate step name or a first step that is not +base+.
  class ConfigurationError < Error; end
end
