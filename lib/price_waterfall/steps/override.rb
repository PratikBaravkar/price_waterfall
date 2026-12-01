# frozen_string_literal: true

module PriceWaterfall
  module Steps
    # Replaces the price when its value is not +nil+ (e.g. a customer price list).
    #
    # @example
    #   Override.new(:price_list, ->(item, ctx) { ctx.dig(:price_list, item[:sku]) })
    #   # trace notes: "no override" / "override (was 4599)"
    class Override < Callable
      private

      def apply(cents, item, ctx)
        price = value(item, ctx)
        return [cents, "no override", true] if price.nil?

        [price, "override (was #{cents})"]
      end

      def check_value(value) = value.nil? ? nil : cents!(value, "override price")
    end
  end
end
