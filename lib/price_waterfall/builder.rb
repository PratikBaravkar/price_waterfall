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
    # Said of a lambda given to {PriceWaterfall.define} that can't take exactly one argument.
    LAMBDA_PROBLEM = "define's lambda must take one argument, the builder"
    # Step settings for which +nil+ means not set, so the shared one is kept: settings passed along
    # (+clock: opts[:clock]+) can be +nil+.
    UNSET_IF_NIL = %i[clock sources operators].freeze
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
    # Checks {PriceWaterfall.define}'s block. A block with no parameters runs with the builder as
    # +self+; any other gets the builder as its first argument, so it must take one positionally.
    # @raise [ConfigurationError] if there is no block, it has parameters but none positional, it
    #   has a required keyword, or it is a lambda that can't take exactly one argument
    def self.check_block!(block)
      raise ConfigurationError, "define needs a block of steps" unless block

      problem = block_problem(block.parameters.map(&:first), block.lambda?)
      raise ConfigurationError, problem if problem
    end

    # @api private
    # @param types [Array<Symbol>] the block's parameter types, as +Proc#parameters+ gives them
    # @param lambda [Boolean]
    # @return [String, nil] what is wrong with the block, or +nil+ when it is fine
    def self.block_problem(types, lambda)
      return LAMBDA_PROBLEM if lambda && (types.empty? || types.count(:req) > 1)
      return if types.empty?
      if types.include?(:keyreq)
        return "define's block can't have required keywords; it gets the builder as its one argument"
      end

      "define's block must take the builder as its first parameter" unless types.intersect?(%i[req opt rest])
    end
    private_class_method :block_problem

    # @return [Array<Steps::Step>] the steps added so far, in order
    def steps = @steps.dup

    # @api private
    # @param registry [Registry, nil]
    # @return [Hash] +sources:+ and +operators:+, the registry's with the ones given added, a name
    #   given replacing the registry's in either its String or Symbol form
    # @raise [ConfigurationError] if +sources+ or +operators+ is not a valid table
    def self.with_registry(registry, sources:, operators:)
      given = { sources: Registered.table(sources, "sources"), operators: Registered.table(operators, "operators") }
      return given unless registry

      given.to_h { |key, own| [key, Builder.merge(registry.public_send(key), own)] }
    end

    # @api private
    # @return [Hash] +shared+ with +own+ added, +own+ replacing an entry in either name form
    def self.merge(shared, own) = shared.reject { |key, _| own.key?(key.to_s) || own.key?(key.to_sym) }.merge(own)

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

    # The shared settings, then the step's own.
    def step_options(name, options) = { **@shared, clock: @clock, **own_options(name, options) }

    # The step's own options, with +if:+ / +unless:+ renamed, {UNSET_IF_NIL} settings that are +nil+
    # left out, and its +sources:+ / +operators:+ added to the shared ones.
    def own_options(name, options)
      check_options!(name, options)
      options = options.transform_keys(RENAMED).reject { |key, value| value.nil? && UNSET_IF_NIL.include?(key) }
      MERGED.each do |key|
        options[key] = Builder.merge(@shared[key], options[key]) if options[key].is_a?(Hash)
      end
      options
    end
  end
end
