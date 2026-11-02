# frozen_string_literal: true

require "time"

module PriceWaterfall
  # Strict parsing of the timestamps configs may contain: time windows (+starts_at:+) and time
  # operands of ordering conditions (+{ ctx: "signup_at", lt: "2026-01-01T00:00:00Z" }+).
  module Timestamp
    # Timestamps must end with a time and a zone (+Z+, +05:30+, +0530+ or +05+), so "midnight"
    # means the same moment on every server. Requiring the time keeps a date alone ("2026-11-27",
    # whose "-27" looks like an offset) out.
    ZONE = /\d{2}:\d{2}(?::\d{2}(?:\.\d+)?)?(?:Z|[+-]\d{2}(?::?\d{2})?)\z/i

    # How a timestamp starts: its date, which {parse} checks was not moved ("2026-02-30" is not March 2).
    DATE = /\A\s*(-?\d+)-(\d\d)-(\d\d)/

    # What a timestamp String must look like, for error messages.
    FORMAT = "an ISO-8601 String with a zone (Z, +05:30, +0530 or +05) and a real date and time " \
             '(e.g. "2026-11-27T00:00:00Z")'

    module_function

    # @param value [Time, String]
    # @return [Time] +value+ itself, or the String parsed
    # @raise [ArgumentError] if +value+ is not a Time or a valid ISO-8601 String with a zone and a
    #   date that exists
    # @example
    #   Timestamp.parse("2026-11-27T00:00:00Z")  # => 2026-11-27 00:00:00 UTC
    #   Timestamp.parse("2026-02-30T00:00:00Z")  # raises ArgumentError
    def parse(value)
      return value if value.is_a?(Time)
      raise ArgumentError, "not a timestamp" unless value.is_a?(String) && value.valid_encoding? && value.match?(ZONE)

      time = Time.iso8601(value)
      raise ArgumentError, "no such date" unless [time.year, time.month, time.day] == date_of(value)

      time
    end

    # @param value [Object]
    # @return [Boolean] whether +value+ is a String that starts like a date, so is meant as a timestamp
    def date_like?(value) = value.is_a?(String) && value.valid_encoding? && value.match?(DATE)

    # @param value [Object] a value that was rejected as a timestamp
    # @return [String, nil] advice for a Date or DateTime, which YAML and Rails often give
    # @example
    #   Timestamp.hint(Date.new(2026, 1, 1))  # => '; a Date has no zone, so write "2026-01-01T00:00:00Z"'
    def hint(value)
      return "; pass a Time instead (date_time.to_time keeps its time and offset)" if value.is_a?(DateTime)

      %(; a Date has no zone, so write "#{value.strftime("%F")}T00:00:00Z") if value.is_a?(Date)
    end

    # @api private
    def date_of(value) = value.match(DATE).captures.map(&:to_i)
    private_class_method :date_of
  end
end
