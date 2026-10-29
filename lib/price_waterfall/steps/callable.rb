# frozen_string_literal: true

module PriceWaterfall
  module Steps
    # Abstract base for steps driven by one value: a callable +(item, ctx)+ or a literal.
    # A literal is checked when the step is built, so a bad one fails at define time.
    class Callable < Step
      # @return [#call] resolver for the step's value
      attr_reader :resolver

      # Also takes +condition:+ / +skip_if:+, see {Step#initialize}.
      #
      # @param name [Symbol, String]
      # @param input [#call, Object] callable +(item, ctx)+ or a literal value
      # @raise [ConfigurationError] if +name+ or a literal +input+ is invalid
      def initialize(name, input, **)
        super(name, **)
        @resolver = Resolver.build(input)
        check_literal
      end

      private

      def value(item, ctx) = check_value(resolver.call(item, ctx))

      # Checks and converts a value from {#resolver}; subclasses override it.
      # @raise [InvalidAmount]
      def check_value(value) = value

      def check_literal
        check_value(resolver.value) if resolver.is_a?(Values::Literal)
      rescue InvalidAmount => e
        raise ConfigurationError, "step #{name.inspect}: #{e.message}"
      end
    end
  end
end
