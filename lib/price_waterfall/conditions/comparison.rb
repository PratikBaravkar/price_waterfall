# frozen_string_literal: true

module PriceWaterfall
  # Conditions described in data, compiled by {Conditions::Compiler}. Each responds to
  # +call(item, ctx)+ and returns +true+ or +false+.
  module Conditions
    # Compares a value from the item or context with an operand:
    # +{ item: "qty", gte: 10 }+, +{ item: "category", in: ["apparel", "shoes"] }+.
    #
    # Values are compared as they are, without converting types: +"10"+ is not +10+. Ordering
    # (+gt+, +gte+, +lt+, +lte+, +between+) only compares two numbers or two Times, so Strings are
    # never ordered alphabetically (+"9" > "10"+). A comparison that can't be made (+nil >= 10+,
    # +"12" >= 10+) is false rather than an error.
    #
    # The bounds for +between+ must be an Array of exactly two; anything else can't be compared. The
    # list for +in+ / +not_in+ is an Array or a Set; a missing (+nil+) list is empty, so
    # +not_in+ a missing exclusion list is true. Any other operand can't be compared, so both are false.
    class Comparison
      include Compiled

      # The list a missing +in+ / +not_in+ operand stands for.
      EMPTY = [].freeze

      # Operators that compare with an operand.
      TESTS = {
        eq: ->(value, operand) { value == operand },
        not_eq: ->(value, operand) { value != operand },
        in: ->(value, operand) { Comparison.list(operand)&.include?(value) || false },
        not_in: ->(value, operand) { Comparison.list(operand)&.include?(value) == false },
        gt: ->(value, operand) { Comparison.order(value, operand)&.positive? || false },
        gte: ->(value, operand) { Comparison.order(value, operand)&.>=(0) || false },
        lt: ->(value, operand) { Comparison.order(value, operand)&.negative? || false },
        lte: ->(value, operand) { Comparison.order(value, operand)&.<=(0) || false },
        between: lambda do |value, bounds|
          next false unless bounds.is_a?(Array) && bounds.size == 2

          (Comparison.order(value, bounds[0])&.>=(0) && Comparison.order(value, bounds[1])&.<=(0)) || false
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
      def call(item, ctx) = test(value.call(item, ctx), operand.call(item, ctx))

      # @param item [Object]
      # @param ctx [Object]
      # @return [Array(Boolean, String)] whether the comparison holds, and why
      def check(item, ctx)
        found = value.call(item, ctx)
        against = operand.call(item, ctx)
        held, comparable = evaluate(found, against)
        [held, Reason.comparison(value, found, operator, [operand, against], held:, comparable:)]
      end

      # @api private
      # @return [Boolean] whether +value+ and +operand+ are of kinds the operator can compare
      def self.comparable?(operator, value, operand)
        case operator
        when :gt, :gte, :lt, :lte then !order(value, operand).nil?
        when :between
          operand.is_a?(Array) && operand.size == 2 && operand.none? { |bound| order(value, bound).nil? }
        when :in, :not_in then !list(operand).nil?
        else true
        end
      end

      # @api private
      # @return [Integer, nil] +left <=> right+ for two real numbers or two Times, otherwise +nil+
      def self.order(left, right)
        return left <=> right if left.is_a?(Time) && right.is_a?(Time)
        return nil unless left.is_a?(Numeric) && right.is_a?(Numeric) && left.real? && right.real?

        left <=> right
      end

      # @api private
      # @return [Array, Set, nil] the operand of +in+ / +not_in+ as a list (+nil+ is empty), or
      #   +nil+ when it isn't one
      def self.list(operand)
        return EMPTY if operand.nil?

        operand if operand.is_a?(Array) || operand.is_a?(Set)
      end

      # @api private
      # @return [Boolean] false for +nil+, +false+, and empty or whitespace-only values (a String
      #   with an invalid encoding is only checked for emptiness)
      def self.present?(value)
        return false if value.nil? || value == false
        return !(value.valid_encoding? ? value.strip : value).empty? if value.is_a?(String)

        !(value.respond_to?(:empty?) && value.empty?)
      end

      private

      # An object from the item or context whose +==+ or +<=>+ raises can't be compared, so the
      # comparison is false. Errors while reading the value or operand (from a registered source,
      # or a context that isn't a Hash) are raised before this.
      # Always +true+ or +false+: +eq+ would otherwise return whatever the value's +==+ returns.
      def test(value, operand)
        @test.call(value, operand) ? true : false
      rescue StandardError
        false
      end

      # {#test}, and whether the two could be compared at all, for a reason; {#call} skips the
      # second part. A test that raised is false and can't be compared, so a value whose +==+ or
      # +<=>+ raises reads "can't be compared".
      def evaluate(value, operand)
        held = @test.call(value, operand) ? true : false
        [held, held || Comparison.comparable?(operator, value, operand)]
      rescue StandardError
        [false, false]
      end
    end
  end
end
