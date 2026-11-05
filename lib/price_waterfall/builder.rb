# frozen_string_literal: true

module PriceWaterfall
  # The DSL behind {PriceWaterfall.define}: one method per step type, each adding a step in the
  # order it is called. +if:+ / +unless:+ become the steps' +condition:+ / +skip_if:+, and the
  # +sources:+, +operators:+ and +clock:+ given to {PriceWaterfall.define} are passed to every
  # step, so data inputs and conditions can use them. A step's own +sources:+ or +operators:+ are
  # added to the shared ones, replacing any with the same name.
  #
  # Every mistake in a call, such as a missing value, an unknown keyword or a wrong number of
  # arguments, raises a {ConfigurationError} naming the step.
  #
  # Inside a block without an argument, +self+ is the builder; give the block an argument
  # (+define do |p|+) to keep the caller's +self+, its methods and instance variables.
  class Builder
    # Step options the DSL renames, so it reads like Ruby's own +if+ / +unless+.
    RENAMED = { if: :condition, unless: :skip_if }.freeze
    # The steps driven by one value, given as an argument or a block, by DSL method.
    VALUE_STEPS = {
      override: Steps::Override, percent: Steps::Percent, surcharge: Steps::Surcharge, amount: Steps::Amount
    }.freeze
    # Settings a step's own Hash is added to, rather than replacing the shared one.
    MERGED = %i[sources operators].freeze

    # @param sources [Hash{Symbol, String => #call}] value sources for every step
    # @param operators [Hash{Symbol, String => #call}] operators for every step's data conditions
    # @param clock [#call, nil] clock for every time-limited step
    # @raise [ConfigurationError] if +sources:+ or +operators:+ is not a Hash of named callables,
    #   or +clock:+ is not a callable taking no arguments, even when no step would use it
    def initialize(sources: {}, operators: {}, clock: nil)
      @shared = { sources: Registered.table(sources, "sources"), operators: Registered.table(operators, "operators") }
      @clock = TimeWindow.check_clock!(clock)
      @steps = []
    end

    # @return [Array<Steps::Step>] the steps added so far, in order
    def steps = @steps.dup

    # Starting price; see {Steps::Base}. Takes a value or a block, not both, and is named +:base+
    # unless a Symbol comes first (+base :msrp do ... end+) or +name:+ is given. Takes +sources:+
    # too; it can't be conditional or time-limited.
    #
    # @overload base(input = nil, name: :base, **options, &block)
    #   @param input [#call, Hash, Integer, nil] callable +(item, ctx)+, value description or cents
    #   @param name [Symbol, String]
    # @overload base(name, input = nil, **options, &block)
    #   @param name [Symbol]
    #   @param input [#call, Hash, Integer, nil]
    # @yieldparam item [Object]
    # @yieldparam ctx [Object]
    # @return [Steps::Base]
    # @raise [ConfigurationError] naming the step
    def base(*args, name: nil, **options, &block)
      args = base_args(args, name)
      name = step_name!("base", args)
      options = { sources: @shared[:sources], **own_options(name, options) }
      add(Steps::Base.new(name, one_input(name, args.drop(1), block), **options))
    end

    # @!method override(name, input = nil, **options, &block)
    #   Replaces the price when the value is not +nil+; see {Steps::Override}.
    #   @return [Steps::Override]
    # @!method percent(name, input = nil, **options, &block)
    #   Percentage discount; see {Steps::Percent}.
    #   @return [Steps::Percent]
    # @!method surcharge(name, input = nil, **options, &block)
    #   Percentage increase; see {Steps::Surcharge}.
    #   @return [Steps::Surcharge]
    # @!method amount(name, input = nil, **options, &block)
    #   Fixed discount in cents; see {Steps::Amount}.
    #   @return [Steps::Amount]
    VALUE_STEPS.each do |method, klass|
      define_method(method) do |*args, **options, &block|
        name = step_name!(method, args)
        add(klass.new(name, one_input(name, args.drop(1), block), **step_options(name, options)))
      end
    end

    # Percentage discount picked by quantity; see {Steps::Tiered}. Write the tiers in braces
    # (+tiered :volume, { 10 => 5 }, quantity: ...+), or Ruby reads them as keywords.
    # @return [Steps::Tiered]
    def tiered(*args, **options)
      name = step_name!("tiered", args)
      add(Steps::Tiered.new(name, *args.drop(1), **step_options(name, options)))
    end

    # Custom step: the callable or block gets +(cents, item, ctx)+ and returns +[new_cents, note]+;
    # see {Steps::Custom}.
    # @return [Steps::Custom]
    def step(*args, **options, &)
      name = step_name!("step", args)
      add(Steps::Custom.new(name, *args.drop(1), **step_options(name, options), &))
    end

    # Rounds to a multiple of +to:+ cents; see {Steps::Round}. Named +:rounding+, which must be the
    # last step; give an earlier rounding its own +name:+.
    #
    # @overload rounding(mode = nil, name: :rounding, **options)
    #   @param mode [Symbol, String, nil] one of {Rounding::MODES}; +nil+ means +:half_up+
    #   @param name [Symbol, String]
    # @return [Steps::Round]
    def rounding(*modes, name: :rounding, **options)
      name = step_name!("rounding", [name])
      if modes.size > 1
        raise ConfigurationError.new("step #{name.inspect}: takes one rounding mode, got #{modes.size}", step: name)
      end

      add(Steps::Round.new(name, mode: modes.first, **step_options(name, options)))
    end

    private

    def add(step)
      @steps << step
      step
    end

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

    def one_input(name, values, block)
      return block if values.empty? && block
      return values.first if values.size == 1 && block.nil?

      problem = if values.empty? then "needs a value or a block"
                elsif block then "takes a value or a block, not both"
                else "takes one value, got #{values.size}"
                end
      raise ConfigurationError.new("step #{name.inspect}: #{problem}", step: name)
    end

    # The shared settings, then the step's own.
    def step_options(name, options) = { **@shared, clock: @clock, **own_options(name, options) }

    # The step's own options, with +if:+ / +unless:+ renamed and its +sources:+ / +operators:+
    # added to the shared ones.
    def own_options(name, options)
      check_options!(name, options)
      options = options.transform_keys(RENAMED)
      MERGED.each do |key|
        options[key] = merge(@shared[key], options[key]) if options[key].is_a?(Hash)
      end
      options
    end

    def check_options!(name, options)
      problem = options_problem(options)
      raise ConfigurationError.new("step #{name.inspect}: #{problem}", step: name) if problem
    end

    def options_problem(options)
      loose = options.keys.grep_v(Symbol)
      unless loose.empty?
        return "#{loose.map { |key| Conditions::Reason.show(key) }.join(", ")} can't be an option name; " \
               "write a Hash argument in braces, such as tiered :volume, { 10 => 5 }, quantity: ..."
      end

      RENAMED.each do |dsl, keyword|
        return "use #{dsl}: or #{keyword}:, not both" if options.key?(dsl) && options.key?(keyword)
      end
      nil
    end

    # +own+ wins, including over the same name written as a String instead of a Symbol.
    def merge(shared, own)
      shared.reject { |key, _| own.key?(key.to_s) || own.key?(key.to_sym) }.merge(own)
    end
  end
end
