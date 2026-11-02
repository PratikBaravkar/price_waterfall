# frozen_string_literal: true

module PriceWaterfall
  module Conditions
    # Turns a condition described in data into an object responding to +call(item, ctx)+ that
    # returns +true+ or +false+. Every problem is reported with where it is, e.g.
    # +condition.all[0]: unknown key "equals"+.
    #
    # Forms:
    # - comparison: a value (+item:+ / +ctx:+ with optional +key:+, or +source:+) and exactly one
    #   operator from {Comparison::OPERATORS}: +{ item: "qty", gte: 10 }+
    # - registered operator: a value and +op:+ (optional +arg:+): +{ ctx: "customer", op: "is_vip" }+
    # - +{ all: [...] }+, +{ any: [...] }+ (non-empty lists), +{ not: {...} }+
    #
    # Operands may be literals or value descriptions (+{ item: "qty", gte: { ctx: "min_qty" } }+).
    # String operands of ordering operators (+gt+, +gte+, +lt+, +lte+, +between+) must look like
    # numbers and are read as numbers, so +"gte": "10"+ from a form works; values from the item and
    # context, and literals given as +{ value: ... }+, are never converted.
    module Compiler
      # Keys that combine other conditions.
      GROUPS = %i[all any not].freeze
      # Operators that order values; their number-looking String operands are read as numbers.
      ORDERING = %i[gt gte lt lte between].freeze
      # Every key a condition may have.
      KEYS = (Resolver::VALUE_KEYS + Comparison::OPERATORS + GROUPS + %i[op arg]).freeze

      module_function

      # @param data [Hash] the condition, with String or Symbol keys
      # @param at [String] where it is, for error messages
      # @param sources [Hash{Symbol, String => #call}] registered value sources
      # @param operators [Hash{Symbol, String => #call}] registered operators
      # @return [#call] the compiled condition
      # @raise [ConfigurationError] if the condition is malformed, naming where
      # @example
      #   condition = Compiler.compile({ "item" => "qty", "gte" => 10 }, at: "condition")
      #   condition.call({ qty: 12 }, {})  # => true
      def compile(data, at:, sources: {}, operators: {})
        raise ConfigurationError, "#{at}: must be a Hash, got #{data.inspect}" unless data.is_a?(Hash)

        keys = Keys.read(data, KEYS, at)
        group = keys.keys & GROUPS
        return compile_group(group.first, keys, at, sources, operators) unless group.empty?

        compile_test(keys, at, sources, operators)
      end

      # @api private
      def compile_group(group, keys, at, sources, operators)
        raise ConfigurationError, "#{at}: #{group} can't be combined with other keys" unless keys.size == 1

        inner = keys[group]
        return Negation.new(compile(inner, at: "#{at}.not", sources:, operators:)) if group == :not

        conditions = compile_list(inner, "#{at}.#{group}", sources, operators)
        (group == :all ? All : Any).new(conditions)
      end

      # @api private
      def compile_list(list, at, sources, operators)
        unless list.is_a?(Array) && !list.empty?
          raise ConfigurationError, "#{at}: must be a non-empty list of conditions, got #{list.inspect}"
        end

        list.each_with_index.map { |condition, index| compile(condition, at: "#{at}[#{index}]", sources:, operators:) }
      end

      # @api private
      def compile_test(keys, at, sources, operators)
        operator = single_operator(keys, at)
        value = Resolver.describe(keys.slice(*Resolver::VALUE_KEYS), sources:, at:)
        if operator == :op
          arg = Resolver.build(keys[:arg], sources:, at: "#{at}.arg")
          return Custom.new(value, keys[:op], arg, operators, at:)
        end

        Comparison.new(value, operator, operand(operator, keys[operator], "#{at}.#{operator}", sources))
      end

      # @api private
      def single_operator(keys, at)
        operators = keys.keys & (Comparison::OPERATORS + [:op])
        unless operators.size == 1
          raise ConfigurationError, "#{at}: needs exactly one operator (#{Comparison::OPERATORS.join(", ")} or op), " \
                                    "got #{operators.empty? ? "none" : operators.join(", ")}"
        end
        raise ConfigurationError, "#{at}: arg only works with op" if keys.key?(:arg) && operators.first != :op

        operators.first
      end

      # @api private
      def operand(operator, data, at, sources)
        case operator
        when :present, :blank
          raise ConfigurationError, "#{at}: must be true, got #{data.inspect}" unless data == true

          Values::Literal.new(true)
        when :in, :not_in then list(operator, data, at, sources, size: nil)
        when :between then list(operator, data, at, sources, size: 2)
        else entry(operator, data, at, sources)
        end
      end

      # @api private
      def list(operator, data, at, sources, size:)
        return Resolver.build(data, sources:, at:) if data.is_a?(Hash)
        unless data.is_a?(Array) && (size.nil? || data.size == size)
          raise ConfigurationError, "#{at}: must be a list#{" of #{size} values" if size}, got #{data.inspect}"
        end

        Values::List.new(data.each_with_index.map { |value, index| entry(operator, value, "#{at}[#{index}]", sources) })
      end

      # @api private
      # Ordering only compares numbers or Times, so a String operand that isn't a number could
      # never match: it is a mistake in the config.
      def entry(operator, data, at, sources)
        return Resolver.build(data, sources:, at:) unless ORDERING.include?(operator) && data.is_a?(String)
        unless data.valid_encoding? && data.strip.match?(Number::PATTERN)
          raise ConfigurationError, "#{at}: must be a number, got #{data.inspect}"
        end

        Values::Literal.new(Number.parse(data, at))
      end
      private_class_method :compile_group, :compile_list, :compile_test, :single_operator, :operand, :list, :entry
    end
  end
end
