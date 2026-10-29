# frozen_string_literal: true

module PriceWaterfall
  # Percentage parsing, maths and formatting shared by the percent, surcharge and tiered steps.
  module Percentage
    # Numeric Strings accepted as percentages: "10", "12.5", ".5", "+3".
    NUMERIC = /\A[+-]?(?:\d+(?:\.\d+)?|\.\d+)\z/

    # Most decimal places {format} prints before falling back to a fraction.
    MAX_DECIMALS = 6

    module_function

    # Converts a percentage to an exact Rational.
    #
    # Floats go through their decimal String form, so +12.5+ becomes exactly +25/2+.
    #
    # @param value [Integer, Rational, Float, BigDecimal, String, nil]
    # @return [Rational, nil] +nil+ when +value+ is +nil+
    # @raise [InvalidAmount] if +value+ is not a finite real number or is outside +0..100+
    # @example
    #   Percentage.parse(12.5)    # => (25/2)
    #   Percentage.parse("10")    # => (10/1)
    def parse(value)
      return nil if value.nil?

      pct = to_rational(value)
      return pct if pct.between?(0, 100)

      raise InvalidAmount, "percentage must be between 0 and 100, got #{value.inspect}"
    end

    # @param cents [Integer]
    # @param pct [Rational]
    # @return [Integer] +pct+ percent of +cents+, rounded half up to whole cents
    # @example
    #   Percentage.of(4599, 10)  # => 460
    def of(cents, pct) = Rounding.apply(Rational(cents) * pct / 100, mode: :half_up)

    # Takes +pct+ percent off +cents+, or adds it, and builds the trace note.
    #
    # @param cents [Integer]
    # @param pct [Rational] a percentage from {parse}
    # @param increase [Boolean] true to add the share, false to subtract it
    # @param suffix [String] appended inside the note's parentheses
    # @return [Array(Integer, String)] new price and trace note
    # @example
    #   Percentage.adjust(4599, 10)                  # => [4139, "-460 (10%)"]
    #   Percentage.adjust(4599, 5, increase: true)   # => [4829, "+230 (5%)"]
    def adjust(cents, pct, increase: false, suffix: "")
      share = of(cents, pct)
      after = increase ? cents + share : cents - share
      [after, "#{increase ? "+" : "-"}#{share} (#{format(pct)}%#{suffix})"]
    end

    # Formats a percentage for trace notes without the % sign.
    #
    # @param pct [Rational]
    # @return [String] "10", "12.5", or a fraction such as "1/3" when the decimal form doesn't end
    # @example
    #   Percentage.format(Rational(25, 2))  # => "12.5"
    def format(pct)
      scale = (0..MAX_DECIMALS).find { |n| (pct * (10**n)).denominator == 1 }
      return pct.to_s if scale.nil?
      return pct.to_i.to_s if scale.zero?

      whole, fraction = (pct * (10**scale)).to_i.divmod(10**scale)
      "#{whole}.#{fraction.to_s.rjust(scale, "0")}"
    end

    # @api private
    def to_rational(value)
      case value
      when Integer, Rational then Rational(value)
      when Numeric then from_number(value)
      when String then value.strip.match?(NUMERIC) ? Rational(value.strip) : not_a_number(value)
      else not_a_number(value)
      end
    end

    # Float, BigDecimal and other Numerics; Floats go through their decimal String form.
    # @api private
    def from_number(value)
      return not_a_number(value) unless value.real? && value.finite?

      value.is_a?(Float) ? Rational(value.to_s) : value.to_r
    end

    # @api private
    def not_a_number(value)
      raise InvalidAmount, "percentage must be a number, got #{value.class} #{value.inspect}"
    end
    private_class_method :to_rational, :from_number, :not_a_number
  end
end
