# frozen_string_literal: true

require "time"

module PriceWaterfall
  # When a step is active: from +starts_at+ (inclusive) until +ends_at+ (exclusive). Either end may
  # be left open.
  #
  # "Now" is +ctx[:now]+ (or +ctx["now"]+) when the context is a Hash that has it, so previews and
  # tests can price "as of" any moment; otherwise it comes from the clock.
  class TimeWindow
    # Timestamps must end with a zone, so "midnight" means the same moment on every server.
    ZONE = /(?:Z|[+-]\d{2}:?\d{2})\z/i

    # The clock used when none is given.
    DEFAULT_CLOCK = -> { Time.now }

    # @return [Time, nil]
    attr_reader :starts_at
    # @return [Time, nil]
    attr_reader :ends_at
    # @return [#call] callable with no arguments returning the current Time
    attr_reader :clock

    # @param starts_at [Time, String, nil] a Time, or an ISO-8601 String with a zone
    # @param ends_at [Time, String, nil] a Time, or an ISO-8601 String with a zone
    # @param clock [#call, nil] callable with no arguments returning the current Time
    # @raise [ConfigurationError] if a timestamp is invalid or has no zone, +starts_at+ is not
    #   before +ends_at+, or +clock+ is not a callable taking no arguments
    def initialize(starts_at: nil, ends_at: nil, clock: nil)
      @starts_at = configured_time(starts_at, "starts_at")
      @ends_at = configured_time(ends_at, "ends_at")
      if @starts_at && @ends_at && @starts_at >= @ends_at
        raise ConfigurationError, "starts_at must be before ends_at, got #{starts_at.inspect} and #{ends_at.inspect}"
      end

      @clock = build_clock(clock)
      freeze
    end

    # @param ctx [Object] the pricing context
    # @return [Time, nil] +ctx[:now]+ / +ctx["now"]+ as a Time, or +nil+ when the context has none
    # @raise [InvalidAmount] if the context's "now" is not a Time or an ISO-8601 String with a zone
    def now_from(ctx)
      return nil unless ctx.is_a?(Hash)

      now = ctx.key?(:now) ? ctx[:now] : ctx["now"]
      now.nil? ? nil : runtime_time(now, "ctx now")
    end

    # @param now [Time] the current time, from {#now_from} or the {#clock}
    # @return [String, nil] the trace note when the step is outside the window, +nil+ when it is active
    # @raise [InvalidAmount] if +now+ is not a Time
    # @example
    #   window = TimeWindow.new(starts_at: "2026-11-27T00:00:00Z")
    #   window.skip_note(Time.utc(2026, 11, 1))  # => "skipped (not active: starts 2026-11-27T00:00:00Z)"
    def skip_note(now)
      now = runtime_time(now, "clock")
      return "skipped (not active: starts #{starts_at.iso8601})" if starts_at && now < starts_at
      return "skipped (expired #{ends_at.iso8601})" if ends_at && now >= ends_at

      nil
    end

    private

    def configured_time(value, label)
      parse_time(value)
    rescue ArgumentError
      raise ConfigurationError, "#{label} must be a Time or an ISO-8601 String with a zone " \
                                "(e.g. \"2026-11-27T00:00:00Z\"), got #{value.inspect}"
    end

    def runtime_time(value, label)
      parse_time(value)
    rescue ArgumentError
      raise InvalidAmount, "#{label} must be a Time or an ISO-8601 String with a zone, got #{value.inspect}"
    end

    # @raise [ArgumentError] if +value+ is not a Time or a valid ISO-8601 String with a zone
    def parse_time(value)
      return nil if value.nil?
      return value if value.is_a?(Time)
      raise ArgumentError unless value.is_a?(String) && value.valid_encoding? && value.match?(ZONE)

      Time.iso8601(value)
    end

    def build_clock(clock)
      return DEFAULT_CLOCK if clock.nil?
      raise ConfigurationError, "clock must be callable, got #{clock.inspect}" unless clock.respond_to?(:call)

      Resolver.check_arity!(clock, 0, "no arguments")
      clock
    end
  end
end
