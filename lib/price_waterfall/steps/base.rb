# frozen_string_literal: true

module PriceWaterfall
  module Steps
    # Starting price. Must be the first step of a pipeline; the price passed in is ignored.
    # It can't be conditional, since a pipeline always needs a starting price.
    #
    # @example
    #   Base.new(:base, ->(item, _ctx) { item[:list_price_cents] })
    class Base < Callable
      # @param name [Symbol, String]
      # @param input [#call, Object] callable +(item, ctx)+ or a literal price in cents
      # @param condition [nil] not allowed
      # @param skip_if [nil] not allowed
      # @raise [ConfigurationError] if +condition:+ or +skip_if:+ is given, or +input+ is invalid
      def initialize(name, input, condition: nil, skip_if: nil)
        super(name, input)
        return if condition.nil? && skip_if.nil?

        raise ConfigurationError.new("step #{self.name.inspect}: base can't take condition: or skip_if:, " \
                                     "a pipeline always needs a starting price", step: self.name)
      end

      private

      def apply(_cents, item, ctx) = [value(item, ctx), "base"]

      def check_value(value) = cents!(value, "base price")

      def input!(cents) = cents
    end
  end
end
