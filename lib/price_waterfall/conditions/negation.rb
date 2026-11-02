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
      # @return [Boolean]
      def call(item, ctx) = !condition.call(item, ctx)
    end
  end
end
