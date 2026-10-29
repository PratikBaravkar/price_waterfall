# frozen_string_literal: true

module PriceWaterfall
  module Steps
    # Percentage discount. The discount is rounded half up to whole cents before it is subtracted.
    # A +nil+ or zero percentage skips the step.
    #
    # @example
    #   Percent.new(:customer_tier, ->(_item, ctx) { ctx[:tier_discount] })
    #   # 4599 at 10% -> 4139, trace note "-460 (10%)"
    class Percent < Callable
      private

      def apply(cents, item, ctx)
        pct = value(item, ctx)
        return [cents, "skipped (no percentage)"] if pct.nil? || pct.zero?

        discount = Percentage.of(cents, pct)
        [cents - discount, "-#{discount} (#{Percentage.format(pct)}%)"]
      end

      def check_value(value) = Percentage.parse(value)
    end
  end
end
