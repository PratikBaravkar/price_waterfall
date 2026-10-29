# frozen_string_literal: true

module PriceWaterfall
  module Steps
    # Abstract base for steps driven by one value: a callable +(item, ctx)+ or a literal.
    # A literal is checked and converted once, when the step is built, so a bad one fails at
    # define time and a good one costs nothing per call.
    class Callable < Step
      # @return [#call] resolver for the step's value; for a literal, a {Values::Literal} holding
      #   the already checked and converted value
      attr_reader :resolver

      # Also takes +condition:+ / +skip_if:+, see {Step#initialize}.
      #
      # @param name [Symbol, String]
      # @param input [#call, Object] callable +(item, ctx)+ or a literal value
      # @raise [ConfigurationError] if +name+ or a literal +input+ is invalid, or a callable +input+
      #   does not take +(item, ctx)+
      def initialize(name, input, **)
        super(name, **)
        configure do
          resolver = Resolver.build(input)
          resolver = Values::Literal.new(check_value(resolver.value)) if resolver.is_a?(Values::Literal)
          @resolver = resolver
        end
      end

      private

      def value(item, ctx)
        return resolver.value if resolver.is_a?(Values::Literal)

        check_value(invoke(resolver, item, ctx))
      end

      # Checks and converts a value from {#resolver}; subclasses override it.
      # @raise [InvalidAmount]
      def check_value(value) = value
    end
  end
end
