# frozen_string_literal: true

module PriceWaterfall
  # Exact rounding of Integer / Rational amounts to the nearest multiple of `to` cents.
  module Rounding
    # `up` / `down` round towards positive / negative infinity.
    ROUNDERS = {
      half_up: ->(units) { units.round(half: :up) },
      bankers: ->(units) { units.round(half: :even) },
      up: lambda(&:ceil),
      down: lambda(&:floor)
    }.freeze
    MODES = ROUNDERS.keys.freeze

    module_function

    def validate!(mode, to)
      unless MODES.include?(mode)
        raise ConfigurationError, "unknown rounding mode #{mode.inspect} (expected one of: #{MODES.join(", ")})"
      end
      return if to.is_a?(Integer) && to.positive?

      raise ConfigurationError, "rounding to: must be a positive Integer, got #{to.inspect}"
    end

    def apply(value, mode:, to: 1)
      validate!(mode, to)
      ROUNDERS.fetch(mode).call(Rational(value) / to) * to
    end
  end
end
