# frozen_string_literal: true

module PriceWaterfall
  module Steps
    # Abstract base for steps driven by one value: a callable +(item, ctx)+ or a literal.
    # A literal is checked and converted once, when the step is built, so a bad one fails at
    # define time and a good one costs nothing per call.
    class Callable < Step
      abstract!

      # @return [#call] resolver for the step's value; for a literal, a {Values::Literal} holding
      #   the already checked and converted value
      attr_reader :resolver

      # Also takes +condition:+ / +skip_if:+, see {Step#initialize}.
      #
      # @param name [Symbol, String]
      # @param input [#call, Hash, Object] callable +(item, ctx)+, a value description such as
      #   +{ ctx: "tier_discount" }+ (see {Resolver.describe}), or a literal value
      # @raise [ConfigurationError] if +name+ or a literal +input+ is invalid, or a callable +input+
      #   does not take +(item, ctx)+
      def initialize(name, input, **)
        super(name, **)
        configure do
          resolver = Resolver.build(input, sources:, at: input_label)
          @literal = resolver.is_a?(Values::Literal)
          @resolver = @literal ? Values::Literal.new(check_value(resolver.value)) : resolver
        end
      end

      private

      # Names the input in error messages about its description.
      def input_label = "value"

      def value(item, ctx) = @literal ? resolver.value : check_value(invoke(resolver, item, ctx))

      # Checks and converts a value from {#resolver}; subclasses override it.
      # @raise [InvalidAmount]
      def check_value(value) = value

      # @param change [Array(Integer, String)] a price and note from {Percentage.adjust}
      # @return [Array(Integer, String, Boolean)] the change, skipped when the share rounded to 0
      #   cents and left the price as it was
      def adjusted(cents, (after, note)) = [after, note, after == cents]
    end
  end
end
