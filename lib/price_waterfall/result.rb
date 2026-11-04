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
      names = entries.map { |entry| Result.escape(entry.step.name) }
      width = names.map(&:length).max
      entries.zip(names).map { |entry, name| Result.line(entry, name.ljust(width)) }.join("\n")
    end

    alias_method :to_s, :explain

    # @yieldparam key [Symbol]
    # @yieldparam value [Object]
    # @return [Hash{Symbol => Object}] +cents+, +version+ and +entries+ (each as {Entry#to_h}), ready
    #   to store as JSON for an audit trail; mapped by the block like +Hash#to_h+ when one is given
    def to_h(&) = { cents:, version:, entries: entries.map(&:to_h) }.to_h(&)

    # Reads a result back from {#to_h}, with Symbol or String keys (as JSON gives them), so a stored
    # price can be explained again. +cents+, when given, must match the entries, so a changed row
    # is caught.
    #
    # @param data [Hash] +entries+ (each as {Entry#to_h}), and optionally +cents+ and +version+
    # @return [Result]
    # @raise [InvalidAmount] if +data+ is not such a Hash, or its values are invalid or don't match
    # @raise [ConfigurationError] if +version+ is neither a String nor +nil+
    # @example
    #   Result.from_h(JSON.parse(stored)).explain
    def self.from_h(data)
      fields = Result.fields(data, %i[cents version entries], "result")
      result = new(entries: Result.stored_entries(fields[:entries]), version: fields[:version])
      return result if !fields.key?(:cents) || fields[:cents] == result.cents

      raise InvalidAmount, "result cents #{fields[:cents].inspect} doesn't match its entries (#{result.cents})"
    end

    # @api private
    # @return [Array<Entry>] the stored entries, each read with {Entry.from_h}
    def self.stored_entries(entries)
      raise InvalidAmount, "result: entries must be an Array, got #{entries.inspect}" unless entries.is_a?(Array)

      entries.each_with_index.map { |entry, index| Entry.from_h(entry, at: "result.entries[#{index}]") }
    end

    # @api private
    # @return [String] one line of {#explain}, for an already escaped and padded name
    def self.line(entry, name) = "#{name}  #{entry.after.to_s.rjust(Result::PRICE_WIDTH)}  #{escape(entry.note)}"

    # @api private
    # @return [Hash{Symbol => Object}] +data+'s entries with Symbol keys
    # @raise [InvalidAmount] unless +data+ is a Hash with only the +allowed+ keys
    def self.fields(data, allowed, at)
      raise InvalidAmount, "#{at} must be a Hash, got #{data.inspect}" unless data.is_a?(Hash)

      Keys.read(data, allowed, at)
    rescue ConfigurationError => e
      raise InvalidAmount, e.message
    end

    # @api private
    # @return [String] +text+ as UTF-8 (whatever it was in, replacing what can't be converted, so
    #   +explain+ can't raise on mixed encodings), with backslashes doubled and control, format
    #   and separator characters written as escapes (+\\t+, +\\u202E+), so each step stays on one
    #   line and a note can't reorder or colour a terminal
    def self.escape(text)
      utf8 = if text.encoding == Encoding::UTF_8 then text.scrub
             else text.encode(Encoding::UTF_8, invalid: :replace, undef: :replace)
             end
      utf8.gsub(/[\\[:cntrl:]\p{Cf}\p{Zl}\p{Zp}]/) { |char| Result.escaped(char) }
    end

    # @api private
    # @return [String] +char+ written as an escape: +\\\\+ for a backslash, its +dump+ form for ASCII
    #   (+\\t+, +\\e+), +\\uXXXX+ otherwise
    def self.escaped(char)
      return "\\\\" if char == "\\"

      char.ascii_only? ? char.dump[1..-2] : format("\\u%04X", char.ord)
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
