# frozen_string_literal: true

module PriceWaterfall
  module Conditions
    # True when every condition is: +{ all: [{...}, {...}] }+.
    class All
      # @return [Array<#call>]
      attr_reader :conditions

      # @param conditions [Array<#call>] at least one condition
      def initialize(conditions)
        @conditions = conditions.dup.freeze
        freeze
      end

      # @param item [Object]
      # @param ctx [Object]
      # @return [Boolean]
      def call(item, ctx) = conditions.all? { |condition| condition.call(item, ctx) }
    end
  end
end
