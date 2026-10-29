# frozen_string_literal: true

module PriceWaterfall
  module Steps
    # Percentage increase. The surcharge is rounded half up to whole cents before it is added.
    # A +nil+ or zero percentage skips the step. Unlike discounts, it may be above 100%.
    #
    # @example
    #   Surcharge.new(:small_order, ->(item, _ctx) { 5 if item[:qty] < 2 })
    #   # 4599 at 5% -> 4829, trace note "+230 (5%)"
    class Surcharge < PercentageChange
      private

      def increase? = true
    end
  end
end
