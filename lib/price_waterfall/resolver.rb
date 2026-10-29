# frozen_string_literal: true

module PriceWaterfall
  # Turns any step input into an object that responds to +call(item, ctx)+, so steps never care
  # whether they were given a Ruby callable or a plain value.
  module Resolver
    module_function

    # @param input [#call, Object] a callable taking +(item, ctx)+, or a literal value
    # @return [#call] +input+ itself if it responds to +call+, otherwise a {Values::Literal}
    # @raise [ConfigurationError] if +input+ is a callable that cannot take +(item, ctx)+
    # @example
    #   Resolver.build(->(item, _ctx) { item[:qty] })  # => the lambda
    #   Resolver.build(10).call(item, ctx)             # => 10
    def build(input)
      return Values::Literal.new(input) unless input.respond_to?(:call)

      check_arity!(input, 2, "(item, ctx)")
      input
    end

    # Checks that a callable can be called with +count+ arguments. Procs from blocks accept any
    # number of arguments, so only lambdas, methods and +call+ methods are checked.
    #
    # @param callable [#call]
    # @param count [Integer] number of arguments it will be called with
    # @param signature [String] the expected arguments, for the error message
    # @return [void]
    # @raise [ConfigurationError] if +callable+ cannot take +count+ arguments
    # @example
    #   Resolver.check_arity!(-> { 10 }, 2, "(item, ctx)")  # raises ConfigurationError
    def check_arity!(callable, count, signature)
      arity = arity_of(callable)
      return if arity.nil? || (arity.negative? ? count >= -arity - 1 : count == arity)

      raise ConfigurationError, "callable must take #{signature}, but it takes #{arity} argument(s)"
    end

    # @api private
    # @return [Integer, nil] +nil+ when the arity is unknown or any number of arguments is accepted
    def arity_of(callable)
      return callable.lambda? ? callable.arity : nil if callable.is_a?(Proc)
      return callable.arity if callable.is_a?(Method)

      callable.method(:call).arity
    rescue NameError
      nil
    end
    private_class_method :arity_of
  end
end
