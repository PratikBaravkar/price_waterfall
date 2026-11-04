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

      # @param condition [#call] a condition to combine in a group or negation
      # @return [#call] +condition+, or a plain callable wrapped so what it raises is user code
      def self.wrap(condition) = condition.is_a?(Builtin) ? condition : UserCode::Callable.new(condition)

      # @param condition [#call] a condition inside a group or negation
      # @param item [Object]
      # @param ctx [Object]
      # @return [Array(Boolean, String)] the condition's {#check}, or for one without a reason (a
      #   callable, a literal), its result and a fact about it: +callable did not hold+
      def self.check(condition, item, ctx)
        return condition.check(item, ctx) if condition.respond_to?(:check)

        held = condition.call(item, ctx) ? true : false
        [held, "#{Reason.label(condition)} #{held ? "held" : "did not hold"}"]
      end
    end
  end
end
