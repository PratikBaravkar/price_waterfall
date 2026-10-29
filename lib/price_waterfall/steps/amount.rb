# frozen_string_literal: true

module PriceWaterfall
  module Steps
    # Fixed discount in cents. A +nil+ or zero amount skips the step.
    #
    # @example
    #   Amount.new(:loyalty, ->(_item, ctx) { ctx[:loyalty_off_cents] })
    #   # 4000 with 500 off -> 3500, trace note "-500 (fixed)"
    class Amount < Callable
      private

      def apply(cents, item, ctx)
        off = value(item, ctx)
        return [cents, "skipped (no amount)"] if off.nil? || off.zero?

        [cents - off, "-#{off} (fixed)"]
      end

      def check_value(value) = value.nil? ? nil : cents!(value, "amount")
    end
  end
end
