# frozen_string_literal: true

module PriceWaterfall
  module Values
    # A value from a function registered in Ruby and named in data: +{ source: "contract_price" }+.
    # Sources are passed in as a Hash of name => callable +(item, ctx)+, so data can only use
    # functions the app chose to expose.
    class Source
      # @return [Symbol] the source's name
      attr_reader :name
      # @return [#call] the registered callable +(item, ctx)+
      attr_reader :callable

      # @param name [String, Symbol] name of a registered source
      # @param sources [Hash{Symbol, String => #call}] the registered sources
      # @param at [String] where the description is, for error messages
      # @raise [ConfigurationError] if +name+ is not registered, or its callable can't take +(item, ctx)+
      def initialize(name, sources, at: "value")
        registered, callable = find(name, sources, at)
        unless callable.respond_to?(:call)
          raise ConfigurationError, "#{at}: source #{registered.to_s.inspect} is not callable, got #{callable.inspect}"
        end

        check_arity(registered, callable, at)
        @name = registered.to_sym
        @callable = callable
        freeze
      end

      # @param item [Object]
      # @param ctx [Object]
      # @return [Object] whatever the registered callable returns
      def call(item, ctx) = callable.call(item, ctx)

      private

      def find(name, sources, at)
        unless name.is_a?(String) || name.is_a?(Symbol)
          raise ConfigurationError, "#{at}: source must be a name, got #{name.inspect}"
        end

        sources.find { |registered, _| registered.to_s == name.to_s } ||
          raise(ConfigurationError, "#{at}: unknown source #{name.to_s.inspect}" \
                                    "#{" (registered: #{sources.keys.join(", ")})" unless sources.empty?}")
      end

      def check_arity(name, callable, at)
        Resolver.check_arity!(callable, 2, "(item, ctx)")
      rescue ConfigurationError => e
        raise ConfigurationError, "#{at}: source #{name.to_s.inspect}: #{e.message}"
      end
    end
  end
end
