# frozen_string_literal: true

module PriceWaterfall
  module Conditions
    # @api private
    # Marks the conditions {Compiler} builds, so a step accepts one as +condition:+ while still
    # rejecting the gem's value resolvers there (+Values::List.new([])+ would always be truthy).
    #
    # Each compiled condition implements +call(item, ctx)+, returning +true+ or +false+ with no
    # extra work, and +check(item, ctx)+, returning the same result with the reason as a String.
    # A step uses +check+ only for a note, after +call+ has skipped it.
    module Compiled
      include Builtin
    end

    # @api private
    # Runs a compiled condition's +check+ through a step's +invoke+, which calls +call+.
    class Explanation
      include Builtin

      # @param condition [Compiled]
      def initialize(condition)
        @condition = condition
        freeze
      end

      # @param item [Object]
      # @param ctx [Object]
      # @return [Array(Boolean, String)] the condition's result and why
      def call(item, ctx) = @condition.check(item, ctx)
    end
  end
end
