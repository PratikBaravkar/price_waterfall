# frozen_string_literal: true

module PriceWaterfall
  module Conditions
    # True when every condition is: +{ all: [{...}, {...}] }+.
    class All < Group
      # @param item [Object]
      # @param ctx [Object]
      # @return [Boolean]
      def call(item, ctx) = conditions.all? { |condition| condition.call(item, ctx) }

      # Stops at the first condition that fails; its reason is the reason.
      #
      # @param item [Object]
      # @param ctx [Object]
      # @return [Array(Boolean, String)] whether every condition holds, and why
      def check(item, ctx)
        reasons = conditions.map do |condition|
          held, why = condition.check(item, ctx)
          return [false, why] unless held

          why
        end
        [true, Reason.join(reasons)]
      end
    end
  end
end
