# frozen_string_literal: true

module PriceWaterfall
  module Conditions
    # True when at least one condition is: +{ any: [{...}, {...}] }+.
    class Any < Group
      # The first condition that holds settles an +any+.
      SETTLES_ON = true
      # How the group is named in data and in errors.
      KEY = "any"

      # @param item [Object]
      # @param ctx [Object]
      # @return [Boolean]
      def call(item, ctx) = @wrapped.any? { |condition| condition.call(item, ctx) }
    end
  end
end
