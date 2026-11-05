# frozen_string_literal: true

module PriceWaterfall
  # The DSL behind {PriceWaterfall.define}: one method per step type, each adding a step in the
  # order it is called. +if:+ / +unless:+ become the steps' +condition:+ / +skip_if:+, and the
  # +sources:+, +operators:+ and +clock:+ given to {PriceWaterfall.define} are passed to every
  # step, so data inputs and conditions can use them.
  #
  # Inside a block without an argument, +self+ is the builder; give the block an argument
  # (+define do |p|+) to keep the caller's +self+, its methods and instance variables.
  class Builder
    # Step options the DSL renames, so it reads like Ruby's own +if+ / +unless+.
    RENAMED = { if: :condition, unless: :skip_if }.freeze

    # @param sources [Hash{Symbol, String => #call}] value sources for every step
    # @param operators [Hash{Symbol, String => #call}] operators for every step's data conditions
    # @param clock [#call, nil] clock for every time-limited step
    def initialize(sources: {}, operators: {}, clock: nil)
      @shared = { sources:, operators: }
      @clock = clock
      @steps = []
    end

    # @return [Array<Steps::Step>] the steps added so far, in order
    def steps = @steps.dup

    # Starting price; see {Steps::Base}. Takes a value or a block, not both.
    #
    # @param input [#call, Hash, Integer, nil] callable +(item, ctx)+, value description or cents
    # @param name [Symbol, String]
    # @yieldparam item [Object]
    # @yieldparam ctx [Object]
    # @return [Steps::Base]
    def base(input = nil, name: :base, &block)
      add(Steps::Base.new(name, one_input(input, block, name), sources: @shared[:sources]))
    end

    # Replaces the price when the value is not +nil+; see {Steps::Override}.
    # @return [Steps::Override]
    def override(name, input = nil, **options, &block)
      add(Steps::Override.new(name, one_input(input, block, name), **step_options(options)))
    end

    # Percentage discount; see {Steps::Percent}.
    # @return [Steps::Percent]
    def percent(name, input = nil, **options, &block)
      add(Steps::Percent.new(name, one_input(input, block, name), **step_options(options)))
    end

    # Percentage increase; see {Steps::Surcharge}.
    # @return [Steps::Surcharge]
    def surcharge(name, input = nil, **options, &block)
      add(Steps::Surcharge.new(name, one_input(input, block, name), **step_options(options)))
    end

    # Fixed discount in cents; see {Steps::Amount}.
    # @return [Steps::Amount]
    def amount(name, input = nil, **options, &block)
      add(Steps::Amount.new(name, one_input(input, block, name), **step_options(options)))
    end

    # Percentage discount picked by quantity; see {Steps::Tiered}.
    # @return [Steps::Tiered]
    def tiered(name, tiers, **options)
      add(Steps::Tiered.new(name, tiers, **step_options(options)))
    end

    # Custom step: the callable or block gets +(cents, item, ctx)+ and returns +[new_cents, note]+;
    # see {Steps::Custom}.
    # @return [Steps::Custom]
    def step(name, callable = nil, **options, &)
      add(Steps::Custom.new(name, callable, **step_options(options), &))
    end

    # Rounds to a multiple of +to:+ cents; see {Steps::Round}. Named +:rounding+, which must be the
    # last step; give an earlier rounding its own +name:+.
    #
    # @param mode [Symbol, String, nil] one of {Rounding::MODES}; +nil+ means +:half_up+
    # @param name [Symbol, String]
    # @return [Steps::Round]
    def rounding(mode = nil, name: :rounding, **options)
      add(Steps::Round.new(name, mode:, **step_options(options)))
    end

    private

    def add(step)
      @steps << step
      step
    end

    def one_input(input, block, name)
      return block || input if input.nil? || block.nil?

      raise ConfigurationError.new("step #{name.to_s.to_sym.inspect}: takes a value or a block, not both",
                                   step: name.to_s.to_sym)
    end

    # The shared settings, then the step's own, with +if:+ / +unless:+ renamed.
    def step_options(options)
      RENAMED.each do |dsl, keyword|
        next unless options.key?(dsl) && options.key?(keyword)

        raise ConfigurationError, "use #{dsl}: or #{keyword}:, not both"
      end
      { **@shared, clock: @clock, **options.transform_keys(RENAMED) }
    end
  end
end
