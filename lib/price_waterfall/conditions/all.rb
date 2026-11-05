# frozen_string_literal: true

module PriceWaterfall
  module Conditions
    # True when every condition is: +{ all: [{...}, {...}] }+.
    class All < Group
      # The first condition that fails settles an +all+.
      SETTLES_ON = false
      # How the group is named in data and in errors.
      KEY = "all"

      # @param item [Object]
      # @param ctx [Object]
      # @return [Boolean]
      def call(item, ctx) = @wrapped.all? { |condition| condition.call(item, ctx) }
    end
  end
end
