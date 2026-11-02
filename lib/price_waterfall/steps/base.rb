# frozen_string_literal: true

module PriceWaterfall
  module Steps
    # Starting price. Must be the first step of a pipeline; the price passed in is ignored.
    # It can't be conditional or time-limited, since a pipeline always needs a starting price.
    #
    # @example
    #   Base.new(:base, ->(item, _ctx) { item[:list_price_cents] })
    class Base < Callable
      # Settings for conditions and time windows, which a starting price can't have.
      UNSUPPORTED = %i[condition skip_if starts_at ends_at clock operators].freeze

      # @param name [Symbol, String]
      # @param input [#call, Hash, Object] callable +(item, ctx)+, a value description or a literal
      #   price in cents
      # @param sources [Hash{Symbol, String => #call}] value sources, see {Step#initialize}
      # @param unsupported [Hash] any of {UNSUPPORTED}; only +nil+ (or an empty +operators:+, the
      #   default for other steps) is allowed, so a builder can pass the same settings to every step
      # @raise [ConfigurationError] if any of {UNSUPPORTED} is set, or +input+ is invalid
      def initialize(name, input, sources: {}, **unsupported)
        super(name, input, sources:, **unsupported.except(*UNSUPPORTED))
        configure do
          given = unsupported.slice(*UNSUPPORTED).reject { |key, value| unset?(key, value) }
          unless given.empty?
            raise ConfigurationError, "base can't take #{given.keys.map { |key| "#{key}:" }.join(", ")}; it is never " \
                                      "skipped, as a pipeline always needs a starting price"
          end
        end
      end

      private

      # Empty +operators:+ is the default for other steps, so it counts as not set.
      def unset?(key, value) = value.nil? || (key == :operators && value.eql?({}))

      def apply(_cents, item, ctx) = [value(item, ctx), "base"]

      def check_value(value) = cents!(value, "base price")

      def input!(cents) = cents
    end
  end
end
