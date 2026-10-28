# frozen_string_literal: true

module PriceWaterfall
  # Exact rounding of Integer / Rational amounts to the nearest multiple of +to+ cents.
  # All maths is done with Rational, never Float.
  module Rounding
    # +half_up+ rounds halves away from zero (2.5 -> 3, -2.5 -> -3), like BigDecimal::ROUND_HALF_UP.
    # +bankers+ rounds halves to the even neighbour (BigDecimal::ROUND_HALF_EVEN).
    # +ceiling+ / +floor+ round towards positive / negative infinity (BigDecimal::ROUND_CEILING / ROUND_FLOOR).
    ROUNDERS = {
      half_up: ->(units) { units.round(half: :up) },
      bankers: ->(units) { units.round(half: :even) },
      ceiling: lambda(&:ceil),
      floor: lambda(&:floor)
    }.freeze

    # Supported rounding modes.
    MODES = ROUNDERS.keys.freeze

    module_function

    # Checks a rounding configuration without rounding anything.
    #
    # @param mode [Symbol] one of {MODES}
    # @param to [Integer] round to the nearest multiple of this many cents
    # @return [void]
    # @raise [ConfigurationError] if +mode+ is unknown or +to+ is not a positive Integer
    def validate!(mode, to)
      unless MODES.include?(mode)
        raise ConfigurationError, "unknown rounding mode #{mode.inspect} (expected one of: #{MODES.join(", ")})"
      end
      return if to.is_a?(Integer) && to.positive?

      raise ConfigurationError, "rounding to: must be a positive Integer, got #{to.inspect}"
    end

    # Rounds +value+ to the nearest multiple of +to+ using +mode+.
    #
    # @param value [Integer, Rational] amount in cents; Floats and other types are rejected
    # @param mode [Symbol] one of {MODES}
    # @param to [Integer] round to the nearest multiple of this many cents
    # @return [Integer] rounded amount in cents
    # @raise [ConfigurationError] if +mode+ or +to+ is invalid (re-checked on every direct call)
    # @raise [InvalidAmount] if +value+ is not an Integer or Rational
    # @example
    #   Rounding.apply(Rational(5, 2), mode: :bankers)  # => 2
    #   Rounding.apply(4139, mode: :half_up, to: 5)     # => 4140
    def apply(value, mode:, to: 1)
      validate!(mode, to)
      unless value.is_a?(Integer) || value.is_a?(Rational)
        raise InvalidAmount, "amount must be Integer cents or a Rational, got #{value.class} #{value.inspect}"
      end

      ROUNDERS.fetch(mode).call(Rational(value) / to) * to
    end
  end
end
