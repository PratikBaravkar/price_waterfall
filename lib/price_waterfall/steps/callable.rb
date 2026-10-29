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
        configure { build_resolver(Resolver.build(input)) }
      end

      private

      # Decides once, at build time, how {#value} gets the value: a literal is checked now and
      # returned as is; a callable's result is checked on every call.
      def build_resolver(resolver)
        if resolver.is_a?(Values::Literal)
          @resolver = Values::Literal.new(check(resolver.value))
          @fetch = ->(_item, _ctx) { @resolver.value }
        else
          @resolver = resolver
          @fetch = ->(item, ctx) { check(invoke(resolver, item, ctx)) }
        end
      end

      def value(item, ctx) = @fetch.call(item, ctx)

      # Runs {#check_value}, turning anything unexpected it raises (e.g. a String with an invalid
      # encoding) into an InvalidAmount.
      def check(value)
        check_value(value)
      rescue Error
        raise
      rescue StandardError => e
        raise InvalidAmount, "invalid value #{value.inspect}: #{e.class}: #{e.message}"
      end

      # Checks and converts a value from {#resolver}; subclasses override it.
      # @raise [InvalidAmount]
      def check_value(value) = value
    end
  end
end
