# frozen_string_literal: true

module PriceWaterfall
  module Steps
    # Checks that a price is whole, non-negative cents, with a hint when it looks like a decimal
    # amount of money.
    module Cents
      module_function

      # @param value [Object]
      # @param label [String] what the value is, for the error message
      # @return [Integer] +value+
      # @raise [InvalidAmount] unless +value+ is a non-negative Integer
      # @example
      #   Cents.check!(45.99, "base price")
      #   # InvalidAmount: base price must be a non-negative Integer of cents, got Float 45.99;
      #   #   convert to Integer cents first (e.g. 45.99 -> 4599)
      def check!(value, label)
        return value if value.is_a?(Integer) && !value.negative?

        shown = Conditions::Reason.show(value)
        # Arrays, Hashes and other objects already show what they are; a Set is written like a list.
        shown = "#{value.class} #{shown}" unless value.is_a?(Array) || shown.start_with?("#<", "{")
        raise InvalidAmount, "#{label} must be a non-negative Integer of cents, got #{shown}#{hint(value)}"
      end

      # @api private
      def hint(value)
        decimal = value.is_a?(Float) || value.is_a?(String) || (defined?(BigDecimal) && value.is_a?(BigDecimal))
        decimal ? "; convert to Integer cents first (e.g. 45.99 -> 4599)" : ""
      end
      private_class_method :hint
    end
  end
end
