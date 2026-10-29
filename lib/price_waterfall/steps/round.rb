# frozen_string_literal: true

module PriceWaterfall
  module Steps
    # Rounds the price to a multiple of +to+ cents. Named +:rounding+ unless a name is given.
    #
    # @example
    #   Round.new(mode: :half_up, to: 5)        # 4139 -> 4140, trace note "half_up to 5"
    #   Round.new(:round_before_tax, mode: :floor)
    class Round < Step
      # @return [Rounding::Rounder] the checked rounding configuration
      attr_reader :rounder

      # Also takes +condition:+ / +skip_if:+, see {Step#initialize}.
      #
      # @param name [Symbol, String] step name, so a pipeline can round more than once
      # @param mode [Symbol, String] one of {Rounding::MODES}
      # @param to [Integer] round to a multiple of this many cents
      # @raise [ConfigurationError] if +name+, +mode+ or +to+ is invalid
      def initialize(name = :rounding, mode: :half_up, to: 1, **)
        super(name, **)
        configure { @rounder = Rounding.rounder(mode, to:) }
      end

      # @return [Symbol] one of {Rounding::MODES}
      def mode = rounder.mode

      # @return [Integer] round to a multiple of this many cents
      def to = rounder.to

      private

      def apply(cents, _item, _ctx) = [rounder.call(cents), "#{mode} to #{to}"]
    end
  end
end
