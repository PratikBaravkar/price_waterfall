# frozen_string_literal: true

module PriceWaterfall
  # @api private
  # One pricing of one item: the moment it prices at, the results of registered sources and
  # operators, and how condition reasons are written.
  #
  # - **"Now" is read once.** Every time-limited step in a run sees the same moment: the +now:+
  #   given to the call, or else each clock is called at most once. Two steps that end at the same
  #   time can't see different sides of it, so a quote at midnight never gets half a promotion.
  # - **Registered sources and operators run once per input within a step.** Their results are
  #   kept until the next step starts, so a skipped step's note doesn't call them again. Inputs are
  #   compared by identity, which is quick and never calls the inputs' own methods; results are
  #   dropped between steps because a step (a custom one) may change the item or context in place,
  #   and the next step must read what is there now.
  #
  # {Pipeline#call} and {Steps::Step#call} start a run and set it for the current fiber while they
  # run, so the steps, sources and conditions inside find it with {.current} and keep their
  # documented +call+ signatures. A run belongs to the thread that started it: a thread started
  # from user code during a run doesn't see it.
  class Run
    # Fiber storage key holding the current run.
    KEY = :price_waterfall_run

    # @return [Time, nil] the moment given to the call, if any
    attr_reader :now

    # @return [Run, nil] the run in progress on this thread, if any
    def self.current
      run = Fiber[KEY]
      run if run&.thread.equal?(Thread.current)
    end

    # @return [Boolean] whether the run in progress, if any, writes condition reasons without values
    def self.hiding_values? = current&.hide_values? || false

    # Runs the block as a run, restoring the previous one afterwards, so a pipeline called from
    # inside another (in a source or a custom step) gets a run of its own.
    #
    # @param now [Time, nil] see {#initialize}
    # @param hide_values [Boolean] see {#initialize}
    # @yieldparam run [Run]
    # @return [Object] what the block returns
    # @raise [InvalidAmount] if +now+ is not a Time
    def self.start(now: nil, hide_values: false)
      run = new(now:, hide_values:)
      previous = Fiber[KEY]
      Fiber[KEY] = run
      begin
        yield run
      ensure
        Fiber[KEY] = previous
      end
    end

    # @param now [Time, nil] the moment to price at; +nil+ asks the clocks
    # @param hide_values [Boolean] write condition reasons without the values read
    # @raise [InvalidAmount] if +now+ is not a Time
    def initialize(now: nil, hide_values: false)
      @now = Run.time!(now) unless nil.equal?(now)
      @hide_values = hide_values
      @thread = Thread.current
      @times = {}.compare_by_identity
      @results = {}.compare_by_identity
    end

    # @api private
    # @return [Thread] the thread that started the run
    attr_reader :thread

    # @return [Boolean] whether condition reasons leave out the values they read
    def hide_values? = @hide_values

    # @param clock [#call] a step's clock
    # @yield calls +clock+, the first time it is needed in this run
    # @return [Object] {#now} when given, otherwise what +clock+ gave the first time it was asked
    def time(clock)
      return now if now

      @times.fetch(clock) { @times[clock] = yield }
    end

    # Calls user code once per callable and inputs, until {#next_step}.
    #
    # @param callable [Object] the source or operator, the first part of the key
    # @param inputs [Array<Object>] what it is called with, compared by identity
    # @yield computes the result; not kept if it raises
    # @return [Object] the result, computed now or earlier in the run
    def remember(callable, *inputs)
      calls = (@results[callable] ||= [])
      found = calls.find { |seen, _| seen.size == inputs.size && seen.zip(inputs).all? { |a, b| a.equal?(b) } }
      return found.last if found

      yield.tap { |result| calls << [inputs, result] }
    end

    # Forgets the results kept by {#remember}, as a new step starts.
    # @return [void]
    def next_step = @results.clear

    # @api private
    # "Now" moves every time window, so only a Time is accepted (a time that says it is one, such
    # as +ActiveSupport::TimeWithZone+, too). Parse a String yourself (+Time.iso8601+) after
    # checking where it came from, so request data can't move the clock.
    # @raise [InvalidAmount] unless +value+ is a Time
    def self.time!(value, label = "now")
      return value if value.is_a?(Time)

      raise InvalidAmount, "#{label} must be a Time, got #{value.class} #{Conditions::Reason.show(value)} " \
                           "(parse Strings yourself, e.g. Time.iso8601, so request data can't set the time)"
    end
  end
end
