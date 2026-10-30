# frozen_string_literal: true

module PriceWaterfall
  module Conditions
    # A test registered in Ruby and named in data: +{ ctx: "customer", op: "is_vip" }+, optionally
    # with +arg:+. Operators are passed in as a Hash of name => callable +(value, arg)+.
    class Custom
      # @return [#call] resolver for the value being tested
      attr_reader :value
      # @return [Symbol] the operator's name
      attr_reader :name
      # @return [#call] resolver for the argument (+nil+ when none is given)
      attr_reader :arg

      # @param value [#call] resolver for the value being tested
      # @param name [String, Symbol] name of a registered operator
      # @param arg [#call] resolver for the argument
      # @param operators [Hash{Symbol, String => #call}] the registered operators
      # @param at [String] where the condition is, for error messages
      # @raise [ConfigurationError] if +name+ is not registered, or its callable can't take +(value, arg)+
      def initialize(value, name, arg, operators, at:)
        registered, @operator = find(name, operators, at)
        @value = value
        @name = registered.to_sym
        @arg = arg
        freeze
      end

      # @param item [Object]
      # @param ctx [Object]
      # @return [Boolean] whether the registered operator returned a truthy value
      def call(item, ctx) = @operator.call(value.call(item, ctx), arg.call(item, ctx)) ? true : false

      private

      def find(name, operators, at)
        unless name.is_a?(String) || name.is_a?(Symbol)
          raise ConfigurationError, "#{at}: op must be a name, got #{name.inspect}"
        end

        registered, operator = operators.find { |key, _| key.to_s == name.to_s }
        raise ConfigurationError, "#{at}: unknown operator #{name.to_s.inspect}" unless operator

        check_callable(name, operator, at)
        [registered, operator]
      end

      def check_callable(name, operator, at)
        raise ConfigurationError, "is not callable, got #{operator.inspect}" unless operator.respond_to?(:call)

        Resolver.check_arity!(operator, 2, "(value, arg)")
      rescue ConfigurationError => e
        raise ConfigurationError, "#{at}: operator #{name.to_s.inspect}: #{e.message}"
      end
    end
  end
end
