# frozen_string_literal: true

module PriceWaterfall
  module Steps
    # Starting price. Must be the first step of a pipeline; the price passed in is ignored.
    #
    # @example
    #   Base.new(:base, ->(item, _ctx) { item[:list_price_cents] })
    class Base < Callable
      private

      def apply(_cents, item, ctx) = [value(item, ctx), "base"]

      def check_value(value) = cents!(value, "base price")

      def input!(cents) = cents
    end
  end
end
