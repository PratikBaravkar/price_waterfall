# frozen_string_literal: true

module PriceWaterfall
  module Steps
    # Abstract base for {Percent} and {Surcharge}: changes the price by a percentage, rounded half
    # up to whole cents. A +nil+ or zero percentage skips the step. Discounts are capped at 100%;
    # increases are not.
    class PercentageChange < Callable
      abstract!

      private

      def apply(cents, item, ctx)
        pct = value(item, ctx)
        return skip(cents, "no percentage") if pct.nil? || pct.zero?

        adjusted(cents, Percentage.adjust(cents, pct, increase: increase?))
      end

      def check_value(value) = Percentage.parse(value, max: increase? ? nil : 100)

      # @return [Boolean] true to add the percentage, false to subtract it
      def increase? = raise(NotImplementedError, "#{self.class} must implement #increase?")
    end
  end
end
