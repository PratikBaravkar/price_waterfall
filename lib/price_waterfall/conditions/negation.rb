# frozen_string_literal: true

module PriceWaterfall
  module Conditions
    # True when the condition is not: +{ not: {...} }+.
    class Negation
      include Compiled

      # @return [#call]
      attr_reader :condition

      # @param condition [#call]
      def initialize(condition)
        @condition = condition
        freeze
      end

      # @param item [Object]
      # @param ctx [Object]
      # @return [Array(Boolean, #call)] whether the condition does not hold, and a callable returning why
      def check(item, ctx)
        held, why = condition.check(item, ctx)
        [!held, -> { "not (#{why.call})" }]
      end
    end
  end
end
