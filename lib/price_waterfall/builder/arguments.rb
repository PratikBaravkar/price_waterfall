# frozen_string_literal: true

module PriceWaterfall
  class Builder
    # @api private
    # Checks of the DSL's arguments, so a mistake in a call raises a {ConfigurationError} naming
    # the step, with a hint where Ruby read a Hash argument as keywords.
    module Arguments
      # Said when +tiered+ gets no tiers but keywords it doesn't take: tiers written without braces.
      TIERS_HINT = "write the tiers in braces, such as tiered :volume, { 10 => 5 }, quantity: ..."
      # The value description keys, as Strings, for {#braces_hint}.
      VALUE_KEY_NAMES = Resolver::VALUE_KEYS.map(&:to_s).freeze

      private

      # +base+'s arguments with the name first, whether it came first or as +name:+.
      def base_args(args, name)
        return [name || :base, *args] unless args.first.is_a?(Symbol)
        return args unless name

        raise ConfigurationError.new("step #{args.first.inspect}: give the name once, as base #{args.first.inspect} " \
                                     "or name: #{args.first.inspect}", step: args.first)
      end

      # The name, checked here so every message can show it.
      def step_name!(method, args)
        raise ConfigurationError, "#{method} needs a step name first" if args.empty?

        StepName.check!(args.first, ConfigurationError, "step name")
      end

      def one_input(method, name, values, block, options)
        return block if values.empty? && block
        return values.first if values.size == 1 && block.nil?

        problem = if values.empty? then "needs a value or a block#{braces_hint(method, name, options)}"
                  elsif block then "takes a value or a block, not both"
                  else "takes one value, got #{values.size}#{name_hint(method, values)}"
                  end
        raise ConfigurationError.new("step #{name.inspect}: #{problem}", step: name)
      end

      # A value description written without braces arrives as keywords (+percent :p, ctx: "pct"+).
      # Keys are matched as Strings too (+percent :p, "ctx" => "pct"+), and shown as they were written.
      def braces_hint(method, name, options)
        key = options.keys.find { |given| VALUE_KEY_NAMES.include?(given.to_s) }
        return "" unless key

        entry = key.is_a?(Symbol) ? "#{key}: ..." : "#{key.inspect} => ..."
        example = if method.to_s == "base" && name == :base then "base({ #{entry} })"
                  else "#{method} #{name.inspect}, { #{entry} }"
                  end
        "; write the value description in braces, such as #{example}"
      end

      # +base "msrp", 4599+: only a Symbol is taken as a name, since a String could be a value.
      def name_hint(method, values)
        return "" unless method.to_s == "base" && values.first.is_a?(String)

        "; a name given first must be a Symbol (base :msrp, ...)"
      end

      def no_block!(method, name, block)
        raise ConfigurationError.new("step #{name.inspect}: #{method} doesn't take a block", step: name) if block
      end

      def check_options!(name, options)
        problem = options_problem(options)
        raise ConfigurationError.new("step #{name.inspect}: #{problem}", step: name) if problem
      end

      def options_problem(options)
        loose = options.keys.grep_v(Symbol)
        unless loose.empty?
          return "#{loose.map { |key| Conditions::Reason.show(key) }.join(", ")} can't be an option name; " \
                 "option names are Symbols, and a Hash argument needs braces"
        end

        RENAMED.each do |dsl, keyword|
          return "use #{dsl}: or #{keyword}:, not both" if options.key?(dsl) && options.key?(keyword)
        end
        nil
      end
    end
  end
end
