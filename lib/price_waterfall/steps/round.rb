# frozen_string_literal: true

module PriceWaterfall
  module Steps
    # Rounds the price to a multiple of +to+ cents. Named +:rounding+ unless a name is given.
    # A name that is also a rounding mode (+Round.new(:floor)+) needs an explicit +mode:+, so it
    # can't be mistaken for one.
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
      # @param mode [Symbol, String, nil] one of {Rounding::MODES}; +nil+ means +:half_up+
      # @param to [Integer] round to a multiple of this many cents
      # @raise [ConfigurationError] if +name+, +mode+ or +to+ is invalid, or +name+ is a rounding
      #   mode and +mode:+ is not given
      def initialize(name = :rounding, mode: nil, to: 1, **)
        super(name, **)
        configure do
          if mode.nil? && Rounding.normalize_mode(self.name)
            raise ConfigurationError, "#{self.name.inspect} is a rounding mode, not a name; " \
                                      "use mode: #{self.name.inspect} (or pass mode: to keep it as the name)"
          end

          @rounder = Rounding.rounder(mode || :half_up, to:)
        end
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
