# frozen_string_literal: true

module PriceWaterfall
  module Conditions
    # True when at least one condition is: +{ any: [{...}, {...}] }+.
    class Any < Group
      # @param item [Object]
      # @param ctx [Object]
      # @return [Boolean]
      def call(item, ctx) = conditions.any? { |condition| condition.call(item, ctx) }

      # Stops at the first condition that holds; its reason is the reason. When none holds, each
      # one's reason is a fact about why it failed, so they are joined with "and".
      #
      # @param item [Object]
      # @param ctx [Object]
      # @return [Array(Boolean, String)] whether any condition holds, and why
      def check(item, ctx)
        reasons = conditions.map do |condition|
          held, why = condition.check(item, ctx)
          return [true, why] if held

          why
        end
        [false, Reason.join(reasons)]
      end
    end
  end
end
