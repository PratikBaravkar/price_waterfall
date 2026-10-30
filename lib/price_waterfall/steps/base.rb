# frozen_string_literal: true

module PriceWaterfall
  module Steps
    # Starting price. Must be the first step of a pipeline; the price passed in is ignored.
    # It can't be conditional or time-limited, since a pipeline always needs a starting price.
    #
    # @example
    #   Base.new(:base, ->(item, _ctx) { item[:list_price_cents] })
    class Base < Callable
      # Also takes +sources:+, see {Step#initialize}.
      #
      # @param name [Symbol, String]
      # @param input [#call, Hash, Object] callable +(item, ctx)+, a value description or a literal
      #   price in cents
      # @param condition [nil] not allowed
      # @param skip_if [nil] not allowed
      # @param starts_at [nil] not allowed
      # @param ends_at [nil] not allowed
      # @raise [ConfigurationError] if a condition or time window is given, or +input+ is invalid
      def initialize(name, input, condition: nil, skip_if: nil, starts_at: nil, ends_at: nil, **)
        super(name, input, **)
        configure do
          unless [condition, skip_if, starts_at, ends_at].all?(&:nil?)
            raise ConfigurationError, "base can't take condition:, skip_if:, starts_at: or ends_at:, " \
                                      "a pipeline always needs a starting price"
          end
        end
      end

      private

      def apply(_cents, item, ctx) = [value(item, ctx), "base"]

      def check_value(value) = cents!(value, "base price")

      def input!(cents) = cents
    end
  end
end
