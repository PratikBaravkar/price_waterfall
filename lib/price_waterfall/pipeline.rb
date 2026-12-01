# frozen_string_literal: true

module PriceWaterfall
  # An ordered list of steps that prices an item: the first step sets the starting price and each
  # one after it changes the price the previous one left. Built by {PriceWaterfall.define} (or
  # directly from steps), checked once when it is built, and frozen, so one pipeline can be kept
  # in a constant and shared across threads.
  #
  # @example
  #   pipeline = PriceWaterfall::Pipeline.new([PriceWaterfall::Steps::Base.new(:base, 4599),
  #                                            PriceWaterfall::Steps::Percent.new(:promo, 10)])
  #   pipeline.call({}, {}).cents  # => 4139
  class Pipeline
    # @return [Array<Steps::Step>] frozen, in the order they run
    attr_reader :steps
    # @return [String, nil] the rule set's version, copied into every {Result}
    attr_reader :version
    # @return [Boolean] whether condition reasons in notes leave out the values they read
    attr_reader :hide_values

    # @param steps [Array<Steps::Step>] a {Steps::Base} first, then the steps that change the price
    # @param version [String, nil] the rule set's version (a date, git sha, database row id ...)
    # @param hide_values [Boolean] write why a data condition skipped a step without the values it
    #   read (+item.qty < 10+ rather than +item.qty 4 < 10+), for results stored where they must not
    #   hold customer data; the values written in the rules themselves are still shown
    # @raise [ConfigurationError] unless the steps form a valid pipeline: a {Steps::Base} first and
    #   only there, unique names, and the step named +:rounding+, if any, a {Steps::Round} and
    #   last; or +version+ is neither a String nor +nil+, or +hide_values+ is not true or false
    def initialize(steps, version: nil, hide_values: false)
      unless [true, false].include?(hide_values)
        raise ConfigurationError, "hide_values: must be true or false, got #{Conditions::Reason.show(hide_values)}"
      end

      @hide_values = hide_values
      @version = Result.version(version)
      @steps = Pipeline.check!(steps).dup.freeze
      freeze
    end

    # Prices one item.
    #
    # @param item [Object] the item being priced, passed to every step
    # @param ctx [Object] the pricing context, passed to every step
    # @param now [Time, nil] the moment to price at, for time-limited steps (an "as of" preview, a
    #   test); +nil+ asks the clock, once for the whole call, so every step sees the same moment
    # @return [Result] the final price with one {Entry} per step
    # @raise [InvalidAmount, StepError] from the step that failed, naming it
    # @raise [InvalidAmount] if +now+ is not a Time
    def call(item, ctx = {}, now: nil)
      Run.start(now:, hide_values:) do
        cents = 0
        entries = steps.map do |step|
          after, note, skipped = step.evaluate(cents, item, ctx)
          Entry.new(step: step.name, before: cents, after:, note:, skipped:).tap { cents = after }
        end
        Result.new(entries:, version:)
      end
    end

    # @return [Array<Symbol>] the steps' names, in order
    def names = steps.map(&:name)

    # @api private
    # @return [Array<Steps::Step>] +steps+, checked
    # @raise [ConfigurationError] naming the first problem
    def self.check!(steps)
      unless steps.is_a?(Array) && steps.all?(Steps::Step)
        raise ConfigurationError, "steps must be an Array of steps, got #{Conditions::Reason.show(steps)}"
      end

      check_base!(steps)
      check_names!(steps)
      check_rounding!(steps)
      steps
    end

    # @api private
    def self.check_base!(steps)
      raise ConfigurationError, "a pipeline needs a base step first" unless steps.first.is_a?(Steps::Base)

      extra = steps.drop(1).find { |step| step.is_a?(Steps::Base) }
      return unless extra

      raise ConfigurationError.new("#{extra.name.inspect}: only the first step can be a base", step: extra.name)
    end

    # @api private
    def self.check_names!(steps)
      repeated, = steps.map(&:name).tally.find { |_, count| count > 1 }
      raise ConfigurationError.new("#{repeated.inspect}: step names must be unique", step: repeated) if repeated
    end

    # @api private
    # The unnamed rounding step rounds the final price, so nothing may change it afterwards; a
    # pipeline that rounds earlier names that step (+rounding :floor, name: :pre_tax+). The name
    # +:rounding+ is kept for it, so a trace's "rounding" line is always the final rounding.
    def self.check_rounding!(steps)
      index = steps.index { |step| step.name == :rounding }
      return if index.nil?
      unless steps[index].is_a?(Steps::Round)
        raise ConfigurationError.new(":rounding: the name :rounding is kept for the rounding step; give this " \
                                     "step another name", step: :rounding)
      end
      return if index == steps.size - 1

      raise ConfigurationError.new(":rounding must be the last step; give an earlier rounding its own name " \
                                   "(rounding :floor, name: :pre_tax)", step: :rounding)
    end
    private_class_method :check_base!, :check_names!, :check_rounding!
  end
end
