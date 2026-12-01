# frozen_string_literal: true

module PriceWaterfall
  # When a step is active: from +starts_at+ (inclusive) until +ends_at+ (exclusive). Either end may
  # be left open.
  #
  # "Now" is +ctx[:now]+ (or +ctx["now"]+) when the context is a Hash that has it, so previews and
  # tests can price "as of" any moment; otherwise it comes from the clock.
  class TimeWindow
    # The clock used when none is given.
    DEFAULT_CLOCK = -> { Time.now }

    # @return [Time, nil]
    attr_reader :starts_at
    # @return [Time, nil]
    attr_reader :ends_at
    # @return [#call] callable with no arguments returning the current Time
    attr_reader :clock

    # @param starts_at [Time, String, nil] a Time, or an ISO-8601 String with a zone; a date alone
    #   ("2026-11-27") or a DateTime is rejected
    # @param ends_at [Time, String, nil] the same forms as +starts_at+
    # @param clock [#call, nil] callable with no arguments returning the current Time
    # @raise [ConfigurationError] if a timestamp is invalid or has no zone, +starts_at+ is not
    #   before +ends_at+, or +clock+ is not a callable taking no arguments
    def initialize(starts_at: nil, ends_at: nil, clock: nil)
      @starts_at = configured_time(starts_at, "starts_at")
      @ends_at = configured_time(ends_at, "ends_at")
      if @starts_at && @ends_at && @starts_at >= @ends_at
        raise ConfigurationError, "starts_at must be before ends_at, got #{Conditions::Reason.show(starts_at)} and #{Conditions::Reason.show(ends_at)}"
      end

      @clock = TimeWindow.check_clock!(clock)
      freeze
    end

    # The window for a step's settings. Any value other than +nil+ counts as set, so
    # +starts_at: false+ is rejected instead of ignored.
    #
    # @param (see #initialize)
    # @return [TimeWindow, nil] +nil+ when neither end is set; +clock+ is still checked
    # @raise (see #initialize)
    def self.build(starts_at:, ends_at:, clock:)
      return new(starts_at:, ends_at:, clock:) unless starts_at.nil? && ends_at.nil?

      check_clock!(clock)
      nil
    end

    # Checks a +clock:+ setting, even for a step without a window, so a mistake never goes unnoticed.
    #
    # @param clock [#call, nil] callable with no arguments returning the current Time
    # @return [#call] the clock, or {DEFAULT_CLOCK} when it is +nil+
    # @raise [ConfigurationError] if +clock+ is not a callable taking no arguments
    def self.check_clock!(clock)
      return DEFAULT_CLOCK if clock.nil?
      unless clock.respond_to?(:call)
        raise ConfigurationError,
              "clock must be callable, got #{Conditions::Reason.show(clock)}"
      end

      Resolver.check_arity!(clock, 0, "no arguments")
      clock
    end

    # "Now" moves every time window, so only a Time object is accepted: request data is always
    # Strings, so a customer can't set it through a context built from params. Parse a String
    # yourself (+Time.iso8601+) for an "as of" preview.
    #
    # @param ctx [Object] the pricing context
    # @return [Time, nil] +ctx[:now]+ (or +ctx["now"]+ when that is missing or +nil+), or +nil+ when
    #   the context has neither or is not a Hash
    # @raise [InvalidAmount] if the context's "now" is not a Time
    def now_from(ctx)
      return nil unless ctx.is_a?(Hash)

      now = ctx[:now] if ctx.key?(:now)
      now = ctx["now"] if now.nil? && ctx.key?("now")
      now.nil? ? nil : time!(now, "ctx now")
    end

    # @param now [Time] the current time, from {#now_from} or the {#clock}
    # @return [String, nil] the frozen trace note when the step is outside the window, +nil+ when it
    #   is active
    # @raise [InvalidAmount] if +now+ is not a Time
    # @example
    #   window = TimeWindow.new(starts_at: "2026-11-27T00:00:00Z")
    #   window.skip_note(Time.utc(2026, 11, 1))  # => "skipped (not active: starts 2026-11-27T00:00:00Z)"
    def skip_note(now)
      now = time!(now, "clock")
      return "skipped (not active: starts #{starts_at.iso8601})".freeze if starts_at && now < starts_at
      return "skipped (expired #{ends_at.iso8601})".freeze if ends_at && now >= ends_at

      nil
    end

    private

    def configured_time(value, label)
      parse_time(value)
    rescue ArgumentError
      raise ConfigurationError, "#{label} must be a Time or #{Timestamp::FORMAT}; a date alone or a DateTime " \
                                "is not accepted, got #{Conditions::Reason.show(value)}"
    end

    def time!(value, label)
      return value if value.is_a?(Time)

      raise InvalidAmount, "#{label} must be a Time, got #{value.class} #{Conditions::Reason.show(value)} " \
                           "(parse Strings yourself, e.g. Time.iso8601, so request data can't set the time)"
    end

    # @raise [ArgumentError] if +value+ is not a Time or a valid ISO-8601 String with a zone
    def parse_time(value) = value.nil? ? nil : Timestamp.parse(value)
  end
end
