# frozen_string_literal: true

module PriceWaterfall
  module Conditions
    # Shared by {All} and {Any}: holds the conditions they combine.
    class Group
      include Compiled

      # @return [Array<#call>]
      attr_reader :conditions

      # @param conditions [Array<#call>] at least one condition
      def initialize(conditions)
        @conditions = conditions.dup.freeze
        freeze
      end
    end
  end
end
