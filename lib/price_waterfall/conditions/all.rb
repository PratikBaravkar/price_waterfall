# frozen_string_literal: true

module PriceWaterfall
  module Conditions
    # True when every condition is: +{ all: [{...}, {...}] }+.
    class All < Group
      # Stops at the first condition that fails; its reason is the reason.
      #
      # @param item [Object]
      # @param ctx [Object]
      # @return [Array(Boolean, #call)] whether every condition holds, and a callable returning why
      def check(item, ctx)
        reasons = conditions.map do |condition|
          held, why = condition.check(item, ctx)
          return [false, why] unless held

          why
        end
        [true, -> { reasons.map(&:call).join(" and ") }]
      end
    end
  end
end
