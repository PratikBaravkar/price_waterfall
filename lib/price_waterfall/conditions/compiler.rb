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
    # Literal operands of ordering operators (+gt+, +gte+, +lt+, +lte+, +between+) must be numbers or
    # Times. Strings are read as numbers (+"gte": "10"+ from a form) or, when they start like a
    # date, as times with a zone (+"lt": "2026-01-01T00:00:00Z"+, parsed like {TimeWindow}
    # timestamps); anything else, such as +nil+ or a Date, is rejected. Values from the item and
    # context, and literals given as +{ value: ... }+, are never converted, so a time in the context
    # must be a Time to compare with a time operand.
    #
    # Conditions nest at most {MAX_DEPTH} levels deep.
    module Compiler
      # Keys that combine other conditions.
      GROUPS = %i[all any not].freeze
      # Operators that order values; their number-looking String operands are read as numbers.
      ORDERING = %i[gt gte lt lte between].freeze
      # How deeply conditions may nest (+all+ / +any+ / +not+), so a hostile config can't exhaust the stack.
      MAX_DEPTH = Resolver::MAX_DEPTH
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
      def compile(data, at:, sources: {}, operators: {}) = compile_at(data, at, sources, operators, 0)

      # @api private
      def compile_at(data, at, sources, operators, depth)
        raise ConfigurationError, "#{at}: must be a Hash, got #{data.inspect}" unless data.is_a?(Hash)
        raise ConfigurationError, "#{at}: conditions nest more than #{MAX_DEPTH} levels deep" if depth > MAX_DEPTH

        keys = Keys.read(data, KEYS, at)
        group = keys.keys & GROUPS
        return compile_group(group.first, keys, at, depth + 1, sources:, operators:) unless group.empty?

        compile_test(keys, data, at, sources:, operators:)
      end

      # @api private
      def compile_group(group, keys, at, depth, sources:, operators:)
        raise ConfigurationError, "#{at}: #{group} can't be combined with other keys" unless keys.size == 1

        inner = keys[group]
        return Negation.new(compile_at(inner, "#{at}.not", sources, operators, depth)) if group == :not

        conditions = compile_list(inner, "#{at}.#{group}", depth, sources:, operators:)
        (group == :all ? All : Any).new(conditions)
      end

      # @api private
      def compile_list(list, at, depth, sources:, operators:)
        unless list.is_a?(Array) && !list.empty?
          raise ConfigurationError, "#{at}: must be a non-empty list of conditions, got #{list.inspect}"
        end

        list.each_with_index.map do |condition, index|
          compile_at(condition, "#{at}[#{index}]", sources, operators, depth)
        end
      end

      # @api private
      def compile_test(keys, data, at, sources:, operators:)
        operator = single_operator(keys, at)
        value = tested_value(keys, data, at, sources)
        if operator == :op
          arg = Resolver.nested(keys[:arg], sources:, at: "#{at}.arg")
          return Custom.new(value, keys[:op], arg, operators, at:)
        end

        Comparison.new(value, operator, operand(operator, keys[operator], "#{at}.#{operator}", sources))
      end

      # @api private
      # Checked here rather than left to {Resolver.describe}, so the error shows the whole condition.
      def tested_value(keys, data, at, sources)
        value = keys.slice(*Resolver::VALUE_KEYS)
        return Resolver.describe(value, sources:, at:) if (value.keys - [:key]).size == 1

        raise ConfigurationError, "#{at}: needs exactly one of item, ctx, source or value to test, got #{data.inspect}"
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
        when :between then range(list(operator, data, at, sources, size: 2), data, at)
        else entry(operator, data, at, sources)
        end
      end

      # @api private
      # A list given as a value description or a callable is resolved when the condition runs.
      def list(operator, data, at, sources, size:)
        return Resolver.nested(data, sources:, at:) if data.is_a?(Hash) || data.respond_to?(:call)

        entries = listed(data, at, size).each_with_index.map do |value, index|
          entry(operator, value, "#{at}[#{index}]", sources)
        end
        return Values::List.new(entries) unless entries.all?(Values::Literal)

        literal_list(entries.map(&:value), size)
      end

      # @api private
      # A list of literals is built once. Strings (SKUs, categories) for +in+ / +not_in+ become a
      # Set, so matching is a lookup rather than a scan; anything else stays an Array, keeping +==+
      # semantics (a Set would not match +10+ with +10.0+).
      def literal_list(values, size)
        strings = size.nil? && values.all?(String)
        Values::Literal.new(strings ? Set.new(values).freeze : values.freeze)
      end

      # @api private
      # +in+ / +not_in+ take an Array or a Set; +between+ takes an Array of +size+.
      def listed(data, at, size)
        return data.to_a if data.is_a?(Set) && size.nil?
        return data if data.is_a?(Array) && (size.nil? || data.size == size)

        raise ConfigurationError, "#{at}: must be a list#{" of #{size} values" if size}, got #{data.inspect}"
      end

      # @api private
      # A +between+ whose bounds are both literals must have them in order, or it could never match.
      def range(bounds, data, at)
        return bounds unless bounds.is_a?(Values::Literal) && bounds.value.is_a?(Array)
        return bounds if Comparison.order(*bounds.value)&.<=(0)

        raise ConfigurationError, "#{at}: must be [low, high], two numbers or two times with low <= high, " \
                                  "got #{data.inspect}"
      end

      # @api private
      # Ordering only compares numbers or Times, so a literal operand that is neither (+nil+, a
      # list, a Date from YAML) could never match: it is a mistake in the config.
      def entry(operator, data, at, sources)
        literal = !data.is_a?(Hash) && !data.respond_to?(:call)
        return Resolver.nested(data, sources:, at:) unless ORDERING.include?(operator) && literal

        Values::Literal.new(ordered(data, at))
      end

      # @api private
      def ordered(data, at)
        return data if data.is_a?(Time)

        Timestamp.date_like?(data) ? Timestamp.parse(data) : Number.parse(data, at)
      rescue ArgumentError, InvalidAmount
        raise ConfigurationError, "#{at}: must be a number, a Time or #{Timestamp::FORMAT}, got #{data.inspect}" \
                                  "#{Timestamp.hint(data)}"
      end
      private_class_method :compile_at, :compile_group, :compile_list, :compile_test, :tested_value, :single_operator,
                           :operand, :list, :literal_list, :listed, :range, :entry, :ordered
    end
  end
end
