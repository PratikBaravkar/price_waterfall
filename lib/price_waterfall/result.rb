# frozen_string_literal: true

module PriceWaterfall
  # A price with its full trace: the final {#cents}, one {Entry} per step, and the +version+ of the
  # rules that produced it, so a stored price can be explained later. Frozen.
  #
  # @example
  #   result.cents    # => 4140
  #   puts result.explain
  #   # base               4599  base
  #   # customer_tier      4139  -460 (10%)
  #   # rounding           4140  half_up to 5
  #
  # @!attribute [r] entries
  #   @return [Array<Entry>] frozen, in the order the steps ran
  # @!attribute [r] version
  #   @return [String, nil] the rule set's version (a date, git sha, database row id ...)
  Result = Data.define(:entries, :version) do
    # @param entries [Array<Entry>] in the order the steps ran; each starts where the previous one ended
    # @param version [String, nil] the rule set's version
    # @raise [InvalidAmount] if +entries+ is not an Array of {Entry} whose prices follow on
    # @raise [ConfigurationError] if +version+ is neither a String nor +nil+
    def initialize(entries:, version: nil)
      unless version.nil? || version.is_a?(String)
        raise ConfigurationError, "version must be a String or nil, got #{version.inspect}"
      end

      super(entries: Result.chain!(entries), version: version && -version)
    end

    # Ruby 3.2's +Data#with+ skips +initialize+; build through +new+ so it is validated too.
    #
    # @param changes [Hash] new +entries:+ and/or +version:+
    # @return [Result]
    # @raise [InvalidAmount, ConfigurationError] if the result is invalid
    # @raise [InvalidAmount] if +changes+ names anything else (+cents+ comes from the entries)
    def with(**changes)
      unknown = changes.keys - Result.members
      raise InvalidAmount, "result can't change #{unknown.join(", ")}; change entries or version" unless unknown.empty?

      self.class.new(entries:, version:, **changes)
    end

    # @return [Integer] the final price in cents: the last entry's +after+, or 0 when there are none
    def cents = entries.empty? ? 0 : entries.last.after

    # One line per step: the name, left-aligned to the longest name; the price after the step,
    # right-aligned; and the note, with control characters escaped (+\\n+, +\\t+, +\\e+) so each step
    # stays on one line and a note can't send escape codes to a terminal or log.
    #
    # @return [String] the lines joined with newlines, without a trailing one
    def explain
      width = entries.map { |entry| entry.step.length }.max
      entries.map { |entry| Result.line(entry, width) }.join("\n")
    end

    alias_method :to_s, :explain

    # @yieldparam key [Symbol]
    # @yieldparam value [Object]
    # @return [Hash{Symbol => Object}] +cents+, +version+ and +entries+ (each as {Entry#to_h}), ready
    #   to store as JSON for an audit trail; mapped by the block like +Hash#to_h+ when one is given
    def to_h(&) = { cents:, version:, entries: entries.map(&:to_h) }.to_h(&)

    # @api private
    # @return [String] one line of {#explain}
    def self.line(entry, width)
      "#{entry.step.to_s.ljust(width)}  #{entry.after.to_s.rjust(Result::PRICE_WIDTH)}  #{escape(entry.note)}"
    end

    # @api private
    # @return [String] +note+ with each control character written as its escape (+"\\t"+); a note
    #   in a broken or ASCII-incompatible encoding is first read as UTF-8, replacing what can't be
    def self.escape(note)
      text = note.encoding.ascii_compatible? ? note.scrub : note.encode("UTF-8", invalid: :replace, undef: :replace)
      text.gsub(/[[:cntrl:]]/) { |char| char.dump[1..-2] }
    end

    # @api private
    # @return [Array<Entry>] +entries+ as a frozen Array, checked to follow on from each other
    def self.chain!(entries)
      unless entries.is_a?(Array) && entries.all?(Entry)
        raise InvalidAmount, "entries must be an Array of PriceWaterfall::Entry, got #{entries.inspect}"
      end

      entries.each_cons(2) do |previous, entry|
        next if entry.before == previous.after

        raise InvalidAmount, "entry #{entry.step.inspect} starts at #{entry.before}, " \
                             "but #{previous.step.inspect} ended at #{previous.after}"
      end
      entries.dup.freeze
    end
  end

  # Width the price column is right-aligned to in {Result#explain}.
  Result::PRICE_WIDTH = 8
end
