# frozen_string_literal: true

module PriceWaterfall
  # Exact parsing of the numbers steps accept (percentages, quantities), shared so they all take
  # the same forms and reject the same things.
  module Number
    # Numeric Strings accepted: "10", "12.5", ".5", "+3". No exponents, no thousands separators.
    PATTERN = /\A[+-]?(?:\d+(?:\.\d+)?|\.\d+)\z/

    # Most decimal places {format} writes exactly.
    MAX_DECIMALS = 20

    module_function

    # Converts +value+ to an exact Integer or Rational.
    #
    # Integers and Rationals are returned unchanged. Floats go through their decimal String form,
    # so +12.5+ becomes exactly +25/2+. BigDecimals convert exactly.
    #
    # @param value [Integer, Rational, Float, BigDecimal, String]
    # @param label [String] what the number is, for the error message
    # @return [Integer, Rational]
    # @raise [InvalidAmount] if +value+ is not a finite real number or a numeric String
    # @example
    #   Number.parse(12.5, "percentage")  # => (25/2)
    #   Number.parse("12", "quantity")    # => (12/1)
    def parse(value, label)
      case value
      when Integer, Rational then value
      when Numeric then from_number(value, label)
      when String then from_string(value, label)
      else invalid(value, label)
      end
    end

    # Writes a parsed, non-negative number for trace notes: exact decimals as decimals ("12",
    # "9.5", "0.0000001"), anything else as its nearest Float ("0.3333333333333333").
    #
    # @param number [Integer, Rational] 0 or more
    # @return [String]
    # @example
    #   Number.format(Rational(19, 2))  # => "9.5"
    def format(number)
      scale = decimal_places(number, MAX_DECIMALS)
      return number.to_f.to_s if scale.nil?
      return number.to_i.to_s if scale.zero?

      whole, fraction = (number * (10**scale)).to_i.divmod(10**scale)
      "#{whole}.#{fraction.to_s.rjust(scale, "0")}"
    end

    # @param number [Integer, Rational]
    # @param max [Integer]
    # @return [Integer, nil] how many decimal places write +number+ exactly, or +nil+ if more
    #   than +max+ would be needed
    # @example
    #   Number.decimal_places(Rational(1, 8), 6)  # => 3
    def decimal_places(number, max) = (0..max).find { |n| (number * (10**n)).denominator == 1 }

    # @api private
    def from_number(value, label)
      return invalid(value, label) unless value.real? && value.finite?

      value.is_a?(Float) ? Rational(value.to_s) : value.to_r
    end

    # @api private
    def from_string(value, label)
      return invalid(value, label) unless value.valid_encoding? && value.strip.match?(PATTERN)

      Rational(value.strip)
    end

    # @api private
    def invalid(value, label)
      raise InvalidAmount, "#{label} must be a number, got #{value.class} #{value.inspect}"
    end
    private_class_method :from_number, :from_string, :invalid
  end
end
