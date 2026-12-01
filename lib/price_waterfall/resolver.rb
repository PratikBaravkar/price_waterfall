# frozen_string_literal: true

module PriceWaterfall
  # Turns any step input into an object that responds to +call(item, ctx)+, so steps never care
  # whether they were given a Ruby callable, a plain value or a value described in data.
  module Resolver
    # Keys of a value description: +item:+ or +ctx:+ (with optional +key:+), +source:+ or +value:+.
    VALUE_KEYS = %i[item ctx key source value].freeze
    # How deeply descriptions may nest through +key:+, so a deep or cyclic config can't exhaust the stack.
    MAX_DEPTH = 32

    module_function

    # @param input [#call, Hash, Object] a callable taking +(item, ctx)+, a value description
    #   (see {describe}) or a literal value
    # @param sources [Hash{Symbol, String => #call}] registered value sources, for +{ source: ... }+
    # @param at [String] where the input is, for error messages
    # @return [#call] the callable itself, a {Values::Path} / {Values::Source} / {Values::Literal}
    #   for a description, or a {Values::Literal}
    # @raise [ConfigurationError] if a callable cannot take +(item, ctx)+ or a description is malformed
    # @example
    #   Resolver.build(->(item, _ctx) { item[:qty] })  # => the lambda
    #   Resolver.build(10).call(item, ctx)             # => 10
    #   Resolver.build({ "item" => "qty" }).call({ qty: 3 }, {})  # => 3
    def build(input, sources: {}, at: "value") = build_at(input, sources, at, 0)

    # Builds a resolver from a value description, with String or Symbol keys:
    #
    # - +{ item: "qty" }+, +{ ctx: "customer.group" }+: a dotted path into the item or context
    # - +{ ctx: "price_list", key: { item: "sku" } }+: the same, then a lookup by +key:+ (a literal
    #   or another description)
    # - +{ source: "contract_price" }+: a registered value source
    # - +{ value: { min: 1, max: 5 } }+: a literal, taken as it is; the way to pass a Hash, which
    #   would otherwise be read as a description
    #
    # @param data [Hash]
    # @param sources [Hash{Symbol, String => #call}] registered value sources
    # @param at [String] where the description is, for error messages
    # @return [Values::Path, Values::Source, Values::Literal]
    # @raise [ConfigurationError] if the description is malformed or +key:+ nests more than
    #   {MAX_DEPTH} levels deep, naming where
    def describe(data, sources: {}, at: "value") = describe_at(data, sources, at, 0)

    # @api private
    # Like {build}, for a value inside a description or a condition. There a Ruby callable runs
    # inside the gem's own code, so it is wrapped to keep what it raises reported as user code.
    #
    # @return [#call] a resolver that is always {Builtin}
    def nested(input, sources: {}, at: "value") = nested_at(input, sources, at, 0)

    # @api private
    def build_at(input, sources, at, depth)
      return describe_at(input, sources, at, depth) if input.is_a?(Hash)
      return Values::Literal.new(input) unless input.respond_to?(:call)

      check_arity!(input, 2, "(item, ctx)")
      input
    end

    # @api private
    def describe_at(data, sources, at, depth)
      raise ConfigurationError, "#{at}: key: lookups nest more than #{MAX_DEPTH} levels deep" if depth > MAX_DEPTH

      keys = Keys.read(data, VALUE_KEYS, at)
      roots = keys.keys - [:key]
      unless roots.size == 1
        raise ConfigurationError,
              "#{at}: needs exactly one of item, ctx, source or value, got #{roots.empty? ? "none" : roots.join(", ")}"
      end

      root = roots.first
      return unkeyed(root, keys, sources, at) unless %i[item ctx].include?(root)

      Values::Path.new(root, keys[root], key: lookup_key(keys, sources, at, depth), at:)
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

      raise ConfigurationError, "callable must take #{signature}, but it takes #{describe_arity(types)}"
    end

    # @api private
    def nested_at(input, sources, at, depth)
      resolver = build_at(input, sources, at, depth)
      resolver.is_a?(Builtin) ? resolver : UserCode::Callable.new(resolver)
    end

    # @api private
    def lookup_key(keys, sources, at, depth)
      keys.key?(:key) ? nested_at(keys[:key], sources, "#{at}.key", depth + 1) : nil
    end

    # @api private
    def unkeyed(root, keys, sources, at)
      raise ConfigurationError, "#{at}: key only works with item or ctx" if keys.key?(:key)

      root == :value ? Values::Literal.new(keys[:value]) : Values::Source.new(keys[:source], sources, at:)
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
    def describe_arity(types)
      min = types.count(:req)
      max = min + types.count(:opt)
      text = if types.include?(:rest) then "#{min} or more arguments"
             elsif max > min then "#{min} to #{max} arguments"
             else "#{min} argument#{"s" unless min == 1}"
             end
      types.include?(:keyreq) ? "#{text} and required keywords" : text
    end
    private_class_method :build_at, :describe_at, :nested_at, :lookup_key, :unkeyed, :parameters_of, :accepts?,
                         :describe_arity
  end
end
