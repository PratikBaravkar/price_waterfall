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
      # @param quantity [#call, Object] callable +(item, ctx)+ or a literal number
      # @raise [ConfigurationError] if +tiers+ is empty, a key is not a positive Integer, a
      #   percentage is invalid, or +quantity+ is a literal that is not a finite number
      def initialize(name, tiers, quantity:, **)
        super(name, **)
        configure do
          @tiers = build_tiers(tiers)
          @quantity = Resolver.build(quantity)
          quantity!(@quantity.value) if @quantity.is_a?(Values::Literal) && !@quantity.value.nil?
        end
      end

      private

      def apply(cents, item, ctx)
        qty = invoke(quantity, item, ctx)
        return [cents, "skipped (no quantity)"] if qty.nil?

        quantity!(qty)
        min, pct = tiers.find { |tier_min, _| qty >= tier_min }
        return [cents, "skipped (qty #{qty} below #{tiers.last.first})"] if min.nil?
        return [cents, "skipped (0% at qty >= #{min})"] if pct.zero?

        Percentage.adjust(cents, pct, suffix: " at qty >= #{min}")
      end

      def quantity!(qty)
        return qty if qty.is_a?(Numeric) && qty.real? && qty.finite?

        raise InvalidAmount, "quantity must be a finite number, got #{qty.class} #{qty.inspect}"
      end

      def build_tiers(tiers)
        unless tiers.is_a?(Hash) && !tiers.empty?
          raise ConfigurationError, "tiers must be a non-empty Hash, got #{tiers.inspect}"
        end

        tiers.map { |min, pct| [tier_min(min), tier_pct(min, pct)].freeze }.sort_by { |min, _| -min }.freeze
      end

      def tier_min(min)
        return min if min.is_a?(Integer) && min.positive?

        raise ConfigurationError, "tier minimum must be a positive Integer, got #{min.inspect}"
      end

      def tier_pct(min, pct)
        Percentage.parse(pct) || raise(ConfigurationError, "tier #{min}: percentage is missing")
      rescue InvalidAmount => e
        raise ConfigurationError, "tier #{min}: #{e.message}"
      end
    end
  end
end
