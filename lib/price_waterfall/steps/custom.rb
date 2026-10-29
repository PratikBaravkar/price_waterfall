# frozen_string_literal: true

module PriceWaterfall
  module Steps
    # Escape hatch for logic the built-in steps don't cover. The callable gets
    # +(cents, item, ctx)+ and returns +[new_cents, note]+.
    #
    # @example
    #   Custom.new(:min_margin, ->(cents, item, _ctx) { [[cents, item[:cost_cents]].max, "floor at cost"] })
    class Custom < Step
      # @return [#call] callable taking +(cents, item, ctx)+
      attr_reader :callable

      # Also takes +condition:+ / +skip_if:+, see {Step#initialize}.
      #
      # @param name [Symbol, String]
      # @param callable [#call] callable taking +(cents, item, ctx)+, e.g. a block
      # @raise [ConfigurationError] if +callable+ does not respond to +call+
      def initialize(name, callable, **)
        super(name, **)
        unless callable.respond_to?(:call)
          raise ConfigurationError, "step #{self.name.inspect}: needs a block or callable, got #{callable.inspect}"
        end

        @callable = callable
      end

      private

      def apply(cents, item, ctx)
        result = callable.call(cents, item, ctx)
        return result if result.is_a?(Array) && result.size == 2 && result.last.is_a?(String)

        raise InvalidAmount, "must return [Integer cents, String note], got #{result.inspect}"
      end
    end
  end
end
