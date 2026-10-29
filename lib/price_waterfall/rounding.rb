# frozen_string_literal: true

module PriceWaterfall
  # Exact rounding of Integer / Rational amounts to a multiple of +to+ cents.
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

    # Looks up a rounding mode by Symbol or String name, so modes read from JSON or YAML work.
    # Only the known names match; arbitrary Strings are never turned into Symbols.
    #
    # @param mode [Symbol, String]
    # @return [Symbol, nil] the matching entry of {MODES}, or +nil+ if there is none
    # @example
    #   Rounding.normalize_mode("half_up")  # => :half_up
    def normalize_mode(mode) = MODES.find { |known| known == mode || known.name == mode }

    # Checks a rounding configuration without rounding anything.
    #
    # @param mode [Symbol, String] one of {MODES}
    # @param to [Integer] round to a multiple of this many cents
    # @return [Symbol] the mode as an entry of {MODES}
    # @raise [ConfigurationError] if +mode+ is unknown or +to+ is not a positive Integer
    def validate!(mode, to)
      normalized = normalize_mode(mode)
      unless normalized
        raise ConfigurationError, "unknown rounding mode #{mode.inspect} (expected one of: #{MODES.join(", ")})"
      end
      return normalized if to.is_a?(Integer) && to.positive?

      raise ConfigurationError, "rounding to: must be a positive Integer, got #{to.inspect}"
    end

    # Rounds +value+ to a multiple of +to+ using +mode+.
    #
    # @param value [Integer, Rational] amount in cents; Floats and other types are rejected
    # @param mode [Symbol, String] one of {MODES}
    # @param to [Integer] round to a multiple of this many cents
    # @return [Integer] rounded amount in cents
    # @raise [ConfigurationError] if +mode+ or +to+ is invalid (re-checked on every direct call)
    # @raise [InvalidAmount] if +value+ is not an Integer or Rational
    # @example
    #   Rounding.apply(Rational(5, 2), mode: :bankers)  # => 2
    #   Rounding.apply(4139, mode: :half_up, to: 5)     # => 4140
    def apply(value, mode:, to: 1) = rounder(mode, to:).call(value)

    # Checks the configuration once and returns a {Rounder} for it, for callers that round many
    # amounts the same way.
    #
    # @param mode [Symbol, String] one of {MODES}
    # @param to [Integer] round to a multiple of this many cents
    # @return [Rounder]
    # @raise [ConfigurationError] if +mode+ or +to+ is invalid
    # @example
    #   to_five = Rounding.rounder(:half_up, to: 5)
    #   to_five.call(4139)  # => 4140
    def rounder(mode, to: 1) = Rounder.new(mode: validate!(mode, to), to:)

    # A checked rounding configuration: build it with {Rounding.rounder}, which validates
    # +mode+ and +to+. Frozen, so it can be shared.
    #
    # @!attribute [r] mode
    #   @return [Symbol] one of {MODES}
    # @!attribute [r] to
    #   @return [Integer] round to a multiple of this many cents
    Rounder = Data.define(:mode, :to) do
      # @param value [Integer, Rational] amount in cents
      # @return [Integer] +value+ rounded to a multiple of {#to} using {#mode}
      # @raise [InvalidAmount] if +value+ is not an Integer or Rational
      def call(value)
        unless value.is_a?(Integer) || value.is_a?(Rational)
          raise InvalidAmount, "amount must be Integer cents or a Rational, got #{value.class} #{value.inspect}"
        end

        ROUNDERS.fetch(mode).call(Rational(value) / to) * to
      end
    end
  end
end
