# frozen_string_literal: true

module PriceWaterfall
  module Values
    # A value from a function registered in Ruby and named in data: +{ source: "contract_price" }+.
    # Sources are passed in as a Hash of name => callable +(item, ctx)+, so data can only use
    # functions the app chose to expose.
    class Source
      include Builtin

      # @return [Symbol] the source's name
      attr_reader :name
      # @return [#call] the registered callable +(item, ctx)+
      attr_reader :callable

      # @param name [String, Symbol] name of a registered source
      # @param sources [Hash{Symbol, String => #call}] the registered sources
      # @param at [String] where the description is, for error messages
      # @raise [ConfigurationError] if +name+ is not registered (see {Registered.find}), or its callable
      #   can't take +(item, ctx)+
      def initialize(name, sources, at: "value")
        @name, @callable = Registered.find(name, sources, kind: "source", key: "source",
                                                          signature: [2, "(item, ctx)"], at:)
        freeze
      end

      # Inside a {Run}, the callable runs once for an item and context; later calls in the run get
      # the same result.
      #
      # @param item [Object]
      # @param ctx [Object]
      # @return [Object] whatever the registered callable returns
      def call(item, ctx)
        run = Run.current
        return UserCode.call(callable, item, ctx) unless run

        run.remember(callable, item, ctx) { UserCode.call(callable, item, ctx) }
      end

      # @return [String] how a trace names this source: +source contract_price+
      def label = "source #{name}"
    end
  end
end
