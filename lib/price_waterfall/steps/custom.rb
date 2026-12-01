# frozen_string_literal: true

module PriceWaterfall
  module Steps
    # Escape hatch for logic the built-in steps don't cover. The callable or block gets
    # +(cents, item, ctx)+ and returns +[new_cents, note]+.
    #
    # @example
    #   Custom.new(:min_margin) { |cents, item, _ctx| [[cents, item[:cost_cents]].max, "floor at cost"] }
    class Custom < Step
      # @return [#call] callable taking +(cents, item, ctx)+
      attr_reader :callable

      # Takes the callable as an argument or a block, not both. Also takes +condition:+ /
      # +skip_if:+, see {Step#initialize}.
      #
      # @param name [Symbol, String]
      # @param callable [#call, nil] callable taking +(cents, item, ctx)+
      # @yieldparam cents [Integer]
      # @yieldparam item [Object]
      # @yieldparam ctx [Object]
      # @yieldreturn [Array(Integer, String)] new price and trace note
      # @raise [ConfigurationError] if there is no callable or block, both are given, or the
      #   callable cannot take +(cents, item, ctx)+
      def initialize(name, callable = nil, **, &block)
        super(name, **)
        configure do
          raise ConfigurationError, "takes a callable or a block, not both" unless callable.nil? || block.nil?

          callable ||= block
          unless callable.respond_to?(:call)
            raise ConfigurationError, "needs a block or callable, got #{Conditions::Reason.show(callable)}"
          end

          Resolver.check_arity!(callable, 3, "(cents, item, ctx)")
        end
        @callable = callable
      end

      private

      def apply(cents, item, ctx)
        result = invoke(callable, cents, item, ctx)
        return result if result.is_a?(Array) && result.size == 2 && result.last.is_a?(String)

        raise InvalidAmount, "must return [Integer cents, String note], got #{Conditions::Reason.show(result)}"
      end
    end
  end
end
