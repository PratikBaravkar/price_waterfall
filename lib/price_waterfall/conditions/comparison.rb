# frozen_string_literal: true

module PriceWaterfall
  # Conditions described in data, compiled by {Conditions::Compiler}. Each responds to
  # +call(item, ctx)+ and returns +true+ or +false+.
  module Conditions
    # Compares a value from the item or context with an operand:
    # +{ item: "qty", gte: 10 }+, +{ item: "category", in: ["apparel", "shoes"] }+.
    #
    # Values are compared as they are, without converting types: +"10"+ is not +10+. A comparison
    # that can't be made (+nil >= 10+, +"a" > 5+) is false rather than an error.
    class Comparison
      # Operators that compare with an operand.
      TESTS = {
        eq: ->(value, operand) { value == operand },
        not_eq: ->(value, operand) { value != operand },
        in: ->(value, operand) { operand.is_a?(Array) && operand.include?(value) },
        not_in: ->(value, operand) { operand.is_a?(Array) && !operand.include?(value) },
        gt: ->(value, operand) { Comparison.order(value, operand)&.positive? || false },
        gte: ->(value, operand) { Comparison.order(value, operand)&.>=(0) || false },
        lt: ->(value, operand) { Comparison.order(value, operand)&.negative? || false },
        lte: ->(value, operand) { Comparison.order(value, operand)&.<=(0) || false },
        between: lambda do |value, (low, high)|
          (Comparison.order(value, low)&.>=(0) && Comparison.order(value, high)&.<=(0)) || false
        end,
        present: ->(value, _operand) { Comparison.present?(value) },
        blank: ->(value, _operand) { !Comparison.present?(value) }
      }.freeze

      # Every operator name, in the order they are documented.
      OPERATORS = TESTS.keys.freeze

      # @return [#call] resolver for the value being tested
      attr_reader :value
      # @return [Symbol] one of {OPERATORS}
      attr_reader :operator
      # @return [#call] resolver for the operand
      attr_reader :operand

      # @param value [#call] resolver for the value being tested
      # @param operator [Symbol] one of {OPERATORS}
      # @param operand [#call] resolver for the operand
      def initialize(value, operator, operand)
        @value = value
        @operator = operator
        @operand = operand
        @test = TESTS.fetch(operator)
        freeze
      end

      # @param item [Object]
      # @param ctx [Object]
      # @return [Boolean]
      def call(item, ctx) = @test.call(value.call(item, ctx), operand.call(item, ctx))

      # @api private
      # @return [Integer, nil] +a <=> b+, or +nil+ when they can't be ordered
      def self.order(left, right)
        return nil if left.nil? || right.nil?

        left <=> right
      end

      # @api private
      # @return [Boolean] false for +nil+, +false+, and empty or whitespace-only values
      def self.present?(value)
        return false if value.nil? || value == false
        return !value.strip.empty? if value.is_a?(String)

        !(value.respond_to?(:empty?) && value.empty?)
      end
    end
  end
end
