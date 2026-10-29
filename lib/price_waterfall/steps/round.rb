# frozen_string_literal: true

module PriceWaterfall
  module Steps
    # Rounds the price to a multiple of +to+ cents. Always named +:rounding+.
    #
    # @example
    #   Round.new(mode: :half_up, to: 5)  # 4139 -> 4140, trace note "half_up to 5"
    class Round < Step
      # @return [Symbol] one of {Rounding::MODES}
      attr_reader :mode
      # @return [Integer] round to a multiple of this many cents
      attr_reader :to

      # Also takes +condition:+ / +skip_if:+, see {Step#initialize}.
      #
      # @param mode [Symbol, String] one of {Rounding::MODES}
      # @param to [Integer] round to a multiple of this many cents
      # @raise [ConfigurationError] if +mode+ or +to+ is invalid
      def initialize(mode: :half_up, to: 1, **)
        super(:rounding, **)
        configure { Rounding.validate!(mode, to) }
        @mode = Rounding.normalize_mode(mode)
        @to = to
      end

      private

      def apply(cents, _item, _ctx) = [Rounding.apply(cents, mode:, to:), "#{mode} to #{to}"]
    end
  end
end
