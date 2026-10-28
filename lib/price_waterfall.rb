# frozen_string_literal: true

require_relative "price_waterfall/version"
require_relative "price_waterfall/error"
require_relative "price_waterfall/configuration_error"
require_relative "price_waterfall/invalid_amount"
require_relative "price_waterfall/step_error"
require_relative "price_waterfall/rounding"

# Layered, explainable price calculation in integer cents.
#
# Pure Ruby with no runtime dependencies. Every result carries the final price and a
# step-by-step trace of how it was reached.
module PriceWaterfall
end
