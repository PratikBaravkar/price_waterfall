# frozen_string_literal: true

require_relative "price_waterfall/version"
require_relative "price_waterfall/error"
require_relative "price_waterfall/configuration_error"
require_relative "price_waterfall/invalid_amount"
require_relative "price_waterfall/step_error"
require_relative "price_waterfall/rounding"
require_relative "price_waterfall/number"
require_relative "price_waterfall/percentage"
require_relative "price_waterfall/keys"
require_relative "price_waterfall/user_code"
require_relative "price_waterfall/registered"
require_relative "price_waterfall/timestamp"
require_relative "price_waterfall/values/literal"
require_relative "price_waterfall/values/path"
require_relative "price_waterfall/values/source"
require_relative "price_waterfall/values/list"
require_relative "price_waterfall/resolver"
require_relative "price_waterfall/conditions/compiled"
require_relative "price_waterfall/conditions/comparison"
require_relative "price_waterfall/conditions/group"
require_relative "price_waterfall/conditions/all"
require_relative "price_waterfall/conditions/any"
require_relative "price_waterfall/conditions/negation"
require_relative "price_waterfall/conditions/custom"
require_relative "price_waterfall/conditions/compiler"
require_relative "price_waterfall/time_window"
require_relative "price_waterfall/steps/cents"
require_relative "price_waterfall/steps/step"
require_relative "price_waterfall/steps/callable"
require_relative "price_waterfall/steps/base"
require_relative "price_waterfall/steps/override"
require_relative "price_waterfall/steps/percentage_change"
require_relative "price_waterfall/steps/percent"
require_relative "price_waterfall/steps/surcharge"
require_relative "price_waterfall/steps/amount"
require_relative "price_waterfall/steps/custom"
require_relative "price_waterfall/steps/tiered"
require_relative "price_waterfall/steps/round"

# Layered, explainable price calculation in integer cents.
#
# Pure Ruby with no runtime dependencies. Every result carries the final price and a
# step-by-step trace of how it was reached.
module PriceWaterfall
end
