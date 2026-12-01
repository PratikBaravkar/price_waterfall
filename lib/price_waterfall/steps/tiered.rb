# frozen_string_literal: true

module PriceWaterfall
  module Steps
    # Percentage discount picked by quantity: the highest tier whose minimum the quantity reaches wins.
    # The step's value is the quantity, a callable +(item, ctx)+ or a literal; +nil+ skips the step.
    # The quantity may be any finite, non-negative number or a numeric String such as "12" (from
    # JSON or params).
    #
    # @example
    #   Tiered.new(:volume, { 10 => 5, 50 => 10 }, quantity: ->(item, _ctx) { item[:qty] })
    #   # qty 60 on 3500 -> 3150, trace note "-350 (10% at qty >= 50)"
    #   # qty 4          -> unchanged, trace note "skipped (qty 4 below 10)"
    class Tiered < Callable
      # @return [Array<Array(Integer, Rational)>] +[min_qty, pct]+ pairs, highest minimum first
      attr_reader :tiers

      # Also takes +condition:+ / +skip_if:+, see {Step#initialize}.
      #
      # @param name [Symbol, String]
      # @param tiers [Hash{Integer, String, Symbol, Numeric => Integer, Rational, Float, BigDecimal, String}]
      #   minimum quantity => percentage; a minimum is any positive whole number, written as
      #   +10+, +10.0+, +"10"+, +"+10"+ or +:"10"+
      # @param quantity [#call, Hash, Object] callable +(item, ctx)+, a value description such as
      #   +{ item: "qty" }+, or a literal number or numeric String
      # @raise [ConfigurationError] if +tiers+ is empty, a minimum is not a positive integer or is
      #   repeated, a percentage is invalid, or +quantity+ is invalid
      def initialize(name, tiers, quantity:, **)
        super(name, quantity, **)
        configure { @tiers = build_tiers(tiers) }
      end

      private

      def input_label = "quantity"

      def apply(cents, item, ctx)
        qty = value(item, ctx)
        return [cents, "skipped (no quantity)"] if qty.nil?

        min, pct = tiers.find { |tier_min, _| qty >= tier_min }
        return [cents, "skipped (qty #{Number.format(qty)} below #{tiers.last.first})"] if min.nil?
        return [cents, "skipped (0% at qty >= #{min})"] if pct.zero?

        Percentage.adjust(cents, pct, suffix: " at qty >= #{min}")
      end

      def check_value(qty)
        return nil if qty.nil?

        number = Number.parse(qty, "quantity")
        return number unless number.negative?

        raise InvalidAmount, "quantity must be 0 or more, got #{Conditions::Reason.show(qty)}"
      end

      def build_tiers(tiers)
        unless tiers.is_a?(Hash) && !tiers.empty?
          raise ConfigurationError, "tiers must be a non-empty Hash, got #{Conditions::Reason.show(tiers)}"
        end

        built = tiers.map { |min, pct| [tier_min(min), tier_pct(min, pct)].freeze }
        check_repeats(built.map(&:first))
        built.sort_by { |min, _| -min }.freeze
      end

      def check_repeats(minimums)
        repeated, = minimums.tally.find { |_, count| count > 1 }
        raise ConfigurationError, "tier #{repeated} is given more than once" if repeated
      end

      # Parsed like quantities (Symbols as their String form, as parsed JSON gives them), then
      # required to be a positive whole number.
      def tier_min(min)
        number = parse_tier_min(min)
        return number.to_i if number&.positive? && number == number.to_i

        raise ConfigurationError, "tier minimum must be a positive Integer, got #{Conditions::Reason.show(min)}"
      end

      # @return [Integer, Rational, nil] +nil+ when +min+ is not a number at all
      def parse_tier_min(min)
        Number.parse(min.is_a?(Symbol) ? min.to_s : min, "tier minimum")
      rescue InvalidAmount
        nil
      end

      def tier_pct(min, pct)
        Percentage.parse(pct) || raise(ConfigurationError, "tier #{min}: percentage is missing")
      rescue InvalidAmount => e
        raise ConfigurationError, "tier #{min}: #{e.message}"
      end
    end
  end
end
