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
  # Inside a block with no parameters, +self+ is the builder; give the block a parameter
  # (+define do |p|+, or any other) to keep the caller's +self+, its methods and instance variables.
  class Builder
    include Arguments

    # Step options the DSL renames, so it reads like Ruby's own +if+ / +unless+.
    RENAMED = { if: :condition, unless: :skip_if }.freeze
    # The steps driven by one value, given as an argument or a block, by DSL method.
    VALUE_STEPS = {
      override: Steps::Override, percent: Steps::Percent, surcharge: Steps::Surcharge, amount: Steps::Amount
    }.freeze
    # Options every step takes, in the DSL's spelling and the steps' own.
    STEP_OPTIONS = %i[if unless condition skip_if starts_at ends_at clock sources operators].freeze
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

    # @api private
    # Checks {PriceWaterfall.define}'s block, which gets the builder as its one argument or as +self+.
    # @raise [ConfigurationError] if there is no block, it has a required keyword, or it is a lambda
    #   that can't take one argument
    def self.check_block!(block)
      raise ConfigurationError, "define needs a block of steps" unless block
      if block.parameters.any? { |type, _| type == :keyreq }
        raise ConfigurationError, "define's block can't have required keywords; it gets the builder as its one argument"
      end
      return unless block.lambda? && ![1, -1, -2].include?(block.arity)

      raise ConfigurationError, "define's lambda must take one argument, the builder"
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
      input = one_input("base", name, args.drop(1), block, options)
      add(Steps::Base.new(name, input, sources: @shared[:sources], **own_options(name, options)))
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
        input = one_input(method, name, args.drop(1), block, options)
        add(klass.new(name, input, **step_options(name, options)))
      end
    end

    # Percentage discount picked by quantity; see {Steps::Tiered}. Write the tiers in braces
    # (+tiered :volume, { 10 => 5 }, quantity: ...+), or Ruby reads them as keywords.
    # @return [Steps::Tiered]
    def tiered(*args, **options, &block)
      name = step_name!("tiered", args)
      no_block!("tiered", name, block)
      if args.size == 1 && !(options.keys - STEP_OPTIONS - [:quantity]).empty?
        raise ConfigurationError.new("step #{name.inspect}: needs its tiers; #{TIERS_HINT}", step: name)
      end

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
    def rounding(*modes, name: :rounding, **options, &block)
      name = step_name!("rounding", [name])
      no_block!("rounding", name, block)
      problem = if modes.size > 1 then "takes one rounding mode, got #{modes.size}"
                elsif !modes.empty? && options.key?(:mode) then "give the mode once, as rounding :floor or mode: :floor"
                end
      raise ConfigurationError.new("step #{name.inspect}: #{problem}", step: name) if problem

      add(Steps::Round.new(name, mode: modes.first, **step_options(name, options)))
    end

    private

    def add(step)
      @steps << step
      step
    end

    # The shared settings, then the step's own. A step's own +clock: nil+ means not set, so it keeps
    # the shared clock, as settings passed along (+clock: opts[:clock]+) can be +nil+.
    def step_options(name, options)
      own = own_options(name, options)
      own.delete(:clock) if own[:clock].nil?
      { **@shared, clock: @clock, **own }
    end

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

    # +own+ wins, including over the same name written as a String instead of a Symbol.
    def merge(shared, own)
      shared.reject { |key, _| own.key?(key.to_s) || own.key?(key.to_sym) }.merge(own)
    end
  end
end
