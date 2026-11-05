# frozen_string_literal: true

module PriceWaterfall
  module Conditions
    # Shared by {All} and {Any}: holds the conditions they combine, and stops at the first one
    # whose result settles the group (a failure for {All}, a success for {Any}).
    class Group
      include Compiled

      # @return [Array<#call>] the conditions as given
      attr_reader :conditions

      # @param conditions [Array<#call>] at least one condition; a plain callable runs as user code
      # @raise [ConfigurationError] unless +conditions+ is a non-empty Array, so a group can't hold
      #   with nothing to say why
      def initialize(conditions)
        unless conditions.is_a?(Array)
          raise ConfigurationError, "#{self.class::KEY} conditions must be an Array, got #{Reason.show(conditions)}"
        end
        raise ConfigurationError, "#{self.class::KEY} needs at least one condition" if conditions.empty?

        @conditions = conditions.dup.freeze
        @wrapped = conditions.map { |condition| Compiled.wrap(condition) }.freeze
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
        reasons = @wrapped.map do |condition|
          held, why = Compiled.check(condition, item, ctx)
          return [held, why] if held == settles_on

          why
        end
        [!settles_on, Reason.join(reasons)]
      end
    end
  end
end
