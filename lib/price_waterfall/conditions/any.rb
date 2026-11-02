# frozen_string_literal: true

module PriceWaterfall
  module Conditions
    # True when at least one condition is: +{ any: [{...}, {...}] }+.
    class Any < Group
      # Stops at the first condition that holds; its reason is the reason.
      #
      # @param item [Object]
      # @param ctx [Object]
      # @return [Array(Boolean, #call)] whether any condition holds, and a callable returning why
      def check(item, ctx)
        reasons = conditions.map do |condition|
          held, why = condition.check(item, ctx)
          return [true, why] if held

          why
        end
        [false, -> { "none of (#{reasons.map(&:call).join("; ")})" }]
      end
    end
  end
end
