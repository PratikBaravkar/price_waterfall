# frozen_string_literal: true

module PriceWaterfall
  module Conditions
    # True when every condition is: +{ all: [{...}, {...}] }+.
    class All < Group
      # @param item [Object]
      # @param ctx [Object]
      # @return [Boolean]
      def call(item, ctx) = conditions.all? { |condition| condition.call(item, ctx) }
    end
  end
end
