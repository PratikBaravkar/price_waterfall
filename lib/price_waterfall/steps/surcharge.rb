# frozen_string_literal: true

module PriceWaterfall
  module Steps
    # Percentage increase. The surcharge is rounded half up to whole cents before it is added.
    # A +nil+ or zero percentage skips the step.
    #
    # @example
    #   Surcharge.new(:small_order, ->(item, _ctx) { 5 if item[:qty] < 2 })
    #   # 4599 at 5% -> 4829, trace note "+230 (5%)"
    class Surcharge < Callable
      private

      def apply(cents, item, ctx)
        pct = value(item, ctx)
        return [cents, "skipped (no percentage)"] if pct.nil? || pct.zero?

        surcharge = Percentage.of(cents, pct)
        [cents + surcharge, "+#{surcharge} (#{Percentage.format(pct)}%)"]
      end

      def check_value(value) = Percentage.parse(value)
    end
  end
end
