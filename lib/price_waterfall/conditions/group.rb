# frozen_string_literal: true

module PriceWaterfall
  module Conditions
    # Shared by {All} and {Any}: holds the conditions they combine, and stops at the first one
    # whose result settles the group (a failure for {All}, a success for {Any}).
    class Group
      include Compiled

      # @return [Array<#call>]
      attr_reader :conditions

      # @param conditions [Array<#call>] at least one condition; a plain callable runs as user code
      def initialize(conditions)
        @conditions = conditions.map { |condition| Group.wrap(condition) }.freeze
        freeze
      end

      # The first condition that settles the group gives the reason. Otherwise every condition's
      # reason is a fact about it, so they are joined with "and".
      #
      # @param item [Object]
      # @param ctx [Object]
      # @return [Array(Boolean, String)] the group's result, and why
      def check(item, ctx)
        settles_on = self.class::SETTLES_ON
        reasons = conditions.map do |condition|
          held, why = Compiled.check(condition, item, ctx)
          return [held, why] if held == settles_on

          why
        end
        [!settles_on, Reason.join(reasons)]
      end

      # @api private
      # @return [#call] +condition+, or a plain callable wrapped so what it raises is user code
      def self.wrap(condition) = condition.is_a?(Builtin) ? condition : UserCode::Callable.new(condition)
    end
  end
end
