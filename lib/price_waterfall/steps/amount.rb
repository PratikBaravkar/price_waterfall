# frozen_string_literal: true

module PriceWaterfall
  module Steps
    # Fixed discount in cents. A +nil+ or zero amount skips the step.
    #
    # When the amount is larger than the price, the price is capped at 0 by default; with
    # +cap: false+ the step raises {InvalidAmount} instead. With capping, a price that is already
    # 0 skips the step.
    #
    # @example
    #   Amount.new(:loyalty, ->(_item, ctx) { ctx[:loyalty_off_cents] })
    #   # 4000 with 500 off -> 3500, trace note "-500 (fixed)"
    #   # 300 with 500 off  -> 0,    trace note "-300 (fixed 500, capped at price)"
    class Amount < Callable
      # @return [Boolean] whether an amount larger than the price caps the price at 0
      attr_reader :cap

      # Also takes +condition:+ / +skip_if:+, see {Step#initialize}.
      #
      # @param name [Symbol, String]
      # @param input [#call, Object] callable +(item, ctx)+ or a literal amount in cents
      # @param cap [Boolean] true to cap the price at 0, false to raise when the amount is larger
      # @raise [ConfigurationError] if +cap+ is not true or false, or +input+ is invalid
      def initialize(name, input, cap: true, **)
        super(name, input, **)
        configure do
          next if [true, false].include?(cap)

          raise ConfigurationError, "cap: must be true or false, got #{Conditions::Reason.show(cap)}"
        end
        @cap = cap
      end

      private

      def apply(cents, item, ctx)
        off = value(item, ctx)
        return [cents, "skipped (no amount)"] if off.nil? || off.zero?
        return [cents - off, "-#{off} (fixed)"] if off <= cents
        raise InvalidAmount, "amount #{off} is more than the price #{cents} (cap: false)" unless cap
        return [cents, "skipped (price is 0)"] if cents.zero?

        [0, "-#{cents} (fixed #{off}, capped at price)"]
      end

      def check_value(value) = value.nil? ? nil : cents!(value, "amount")
    end
  end
end
