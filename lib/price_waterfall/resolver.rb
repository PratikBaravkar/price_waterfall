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
      types = parameters_of(callable)&.map(&:first)
      return if types.nil? || accepts?(types, count)

      raise ConfigurationError, "callable must take #{signature}, but it takes #{describe(types)}"
    end

    # @api private
    # @return [Array<Array(Symbol, Symbol)>, nil] +nil+ when the parameters can't be read or any
    #   number of arguments is accepted (a proc from a block)
    def parameters_of(callable)
      return callable.lambda? ? callable.parameters : nil if callable.is_a?(Proc)
      return callable.parameters if callable.is_a?(Method)

      Object.instance_method(:method).bind_call(callable, :call).parameters
    rescue NameError, TypeError => e
      # No readable #call method (e.g. it is answered by method_missing): skip the check. A
      # NoMethodError, though, is a bug in the callable itself and must not be hidden.
      raise if e.is_a?(NoMethodError)

      nil
    end

    # @api private
    def accepts?(types, count)
      return false if types.include?(:keyreq) || count < types.count(:req)

      types.include?(:rest) || count <= types.count(:req) + types.count(:opt)
    end

    # @api private
    def describe(types)
      min = types.count(:req)
      max = min + types.count(:opt)
      text = if types.include?(:rest) then "#{min} or more arguments"
             elsif max > min then "#{min} to #{max} arguments"
             else "#{min} argument#{"s" unless min == 1}"
             end
      types.include?(:keyreq) ? "#{text} and required keywords" : text
    end
    private_class_method :parameters_of, :accepts?, :describe
  end
end
