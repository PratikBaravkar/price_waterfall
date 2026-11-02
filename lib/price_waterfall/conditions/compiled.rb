# frozen_string_literal: true

module PriceWaterfall
  module Conditions
    # @api private
    # Marks the conditions {Compiler} builds, so a step accepts one as +condition:+ while still
    # rejecting the gem's value resolvers there (+Values::List.new([])+ would always be truthy).
    #
    # Each compiled condition implements +check(item, ctx)+, returning whether it holds and a
    # callable that says why, built only when a trace note needs it.
    module Compiled
      include Builtin

      # @param item [Object]
      # @param ctx [Object]
      # @return [Boolean]
      def call(item, ctx) = check(item, ctx).first
    end
  end
end
