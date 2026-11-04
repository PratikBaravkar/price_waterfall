# frozen_string_literal: true

module PriceWaterfall
  module Conditions
    # True when the condition is not: +{ not: {...} }+.
    class Negation
      include Compiled

      # @return [#call] the condition as given
      attr_reader :condition

      # @param condition [#call] a plain callable runs as user code
      def initialize(condition)
        @condition = condition
        @wrapped = Compiled.wrap(condition)
        freeze
      end

      # @param item [Object]
      # @param ctx [Object]
      # @return [Boolean]
      def call(item, ctx) = @wrapped.call(item, ctx) ? false : true

      # The inner reason is already a fact (+item.qty 4 < 10+), true whichever way the negation
      # went, so it is passed through unchanged.
      #
      # @param item [Object]
      # @param ctx [Object]
      # @return [Array(Boolean, String)] whether the condition does not hold, and why
      def check(item, ctx)
        held, why = Compiled.check(@wrapped, item, ctx)
        [!held, why]
      end
    end
  end
end
