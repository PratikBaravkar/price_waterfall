# frozen_string_literal: true

module PriceWaterfall
  module Steps
    # Percentage discount picked by quantity: the highest tier whose minimum the quantity reaches wins.
    #
    # @example
    #   Tiered.new(:volume, { 10 => 5, 50 => 10 }, quantity: ->(item, _ctx) { item[:qty] })
    #   # qty 60 on 3500 -> 3150, trace note "-350 (10% at qty >= 50)"
    #   # qty 4          -> unchanged, trace note "skipped (qty 4 below 10)"
    class Tiered < Step
      # @return [Array<Array(Integer, Rational)>] +[min_qty, pct]+ pairs, highest minimum first
      attr_reader :tiers
      # @return [#call] resolver for the quantity
      attr_reader :quantity

      # Also takes +condition:+ / +skip_if:+, see {Step#initialize}.
      #
      # @param name [Symbol, String]
      # @param tiers [Hash{Integer => Integer, Rational, Float, BigDecimal, String}] minimum quantity => percentage
      # @param quantity [#call, Object] callable +(item, ctx)+ or a literal
      # @raise [ConfigurationError] if +tiers+ is empty, a key is not a positive Integer or a
      #   percentage is invalid
      def initialize(name, tiers, quantity:, **)
        super(name, **)
        @tiers = build_tiers(tiers)
        @quantity = Resolver.build(quantity)
      end

      private

      def apply(cents, item, ctx)
        qty = quantity.call(item, ctx)
        return [cents, "skipped (no quantity)"] if qty.nil?

        quantity!(qty)
        min, pct = tiers.find { |tier_min, _| qty >= tier_min }
        return [cents, "skipped (qty #{qty} below #{tiers.last.first})"] if min.nil?

        discount = Percentage.of(cents, pct)
        [cents - discount, "-#{discount} (#{Percentage.format(pct)}% at qty >= #{min})"]
      end

      def quantity!(qty)
        return qty if qty.is_a?(Numeric) && qty.real?

        raise InvalidAmount, "quantity must be a number, got #{qty.class} #{qty.inspect}"
      end

      def build_tiers(tiers)
        unless tiers.is_a?(Hash) && !tiers.empty?
          raise ConfigurationError, "step #{name.inspect}: tiers must be a non-empty Hash, got #{tiers.inspect}"
        end

        tiers.map { |min, pct| [tier_min(min), tier_pct(min, pct)].freeze }.sort_by { |min, _| -min }.freeze
      end

      def tier_min(min)
        return min if min.is_a?(Integer) && min.positive?

        raise ConfigurationError, "step #{name.inspect}: tier minimum must be a positive Integer, got #{min.inspect}"
      end

      def tier_pct(min, pct)
        Percentage.parse(pct) || raise(InvalidAmount, "percentage is missing")
      rescue InvalidAmount => e
        raise ConfigurationError, "step #{name.inspect}: tier #{min}: #{e.message}"
      end
    end
  end
end
