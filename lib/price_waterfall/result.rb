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
    # @param version [String, nil] the rule set's version, kept in UTF-8 so {#to_h} can be written
    #   as JSON
    # @raise [InvalidAmount] if +entries+ is not an Array of {Entry} whose prices follow on
    # @raise [ConfigurationError] if +version+ is neither a String nor +nil+
    def initialize(entries:, version: nil)
      super(entries: Result.chain!(entries), version: Result.version(version))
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
    # @raise [InvalidAmount] if +data+ is not such a Hash, or its values (including +version+) are
    #   invalid or don't match, so one rescue catches every bad stored row
    # @example
    #   Result.from_h(JSON.parse(stored)).explain
    def self.from_h(data)
      fields = Result.fields(data, %i[cents version entries], "result")
      raise InvalidAmount, "result: missing entries" unless fields.key?(:entries)

      result = new(entries: Result.stored_entries(fields[:entries]), version: Result.stored_version(fields[:version]))
      fields.key?(:cents) ? Result.check_cents!(result, fields[:cents]) : result
    end

    # @api private
    # Shared with {Pipeline}, which keeps its version the same way.
    # @return [String, nil] +version+ in UTF-8, frozen
    # @raise [ConfigurationError] unless +version+ is a String or +nil+
    def self.version(version)
      return version && -Result.utf8(version) if version.nil? || version.is_a?(String)

      raise ConfigurationError, "version must be a String or nil, got #{Conditions::Reason.show(version)}"
    end

    # @api private
    # @return [String, nil] +version+
    # @raise [InvalidAmount] unless it is a String or +nil+, so a bad stored row raises the same
    #   error as any other bad value
    def self.stored_version(version)
      return version if version.nil? || version.is_a?(String)

      raise InvalidAmount, "result: version must be a String or nil, got #{Conditions::Reason.show(version)}"
    end

    # @api private
    # @return [Result] +result+
    # @raise [InvalidAmount] unless +cents+ is Integer cents matching +result+'s entries
    def self.check_cents!(result, cents)
      return result if Steps::Cents.check!(cents, "result cents") == result.cents

      raise InvalidAmount, "result cents #{cents} doesn't match its entries (#{result.cents})"
    end

    # @api private
    # @return [Array<Entry>] the stored entries, each read with {Entry.from_h}
    def self.stored_entries(entries)
      unless entries.is_a?(Array)
        raise InvalidAmount, "result: entries must be an Array, got #{Conditions::Reason.show(entries)}"
      end

      entries.each_with_index.map { |entry, index| Result.stored_entry(entry, "result.entries[#{index}]") }
    end

    # @api private
    # @return [Entry] +entry+ read with {Entry.from_h}
    # @raise [InvalidAmount] naming +at+, so a bad value in a long trace can be found
    def self.stored_entry(entry, at)
      Entry.from_h(entry, at:)
    rescue InvalidAmount => e
      raise if e.message.start_with?("#{at}:")

      raise InvalidAmount, "#{at}: #{e.message}"
    end

    # @api private
    # @return [String] one line of {#explain}, for an already escaped and padded name
    def self.line(entry, name) = "#{name}  #{entry.after.to_s.rjust(Result::PRICE_WIDTH)}  #{escape(entry.note)}"

    # @api private
    # @return [Hash{Symbol => Object}] +data+'s entries with Symbol keys
    # @raise [InvalidAmount] unless +data+ is a Hash with only the +allowed+ keys
    def self.fields(data, allowed, at)
      raise InvalidAmount, "#{at}: must be a Hash, got #{Conditions::Reason.show(data)}" unless data.is_a?(Hash)

      Keys.read(data, allowed, at)
    rescue ConfigurationError => e
      raise InvalidAmount, e.message
    end

    # @api private
    # @return [String] +text+ as UTF-8 (see {.utf8}), with the characters in {ESCAPED} written as
    #   escapes (+\\t+, +\\u202E+), so each step stays on one line and a note can't reorder or
    #   colour a terminal or hide text. Backslashes are kept as they are, so a value a condition
    #   reason wrote with +inspect+ (+"5\\" screen"+) isn't escaped twice.
    def self.escape(text) = utf8(text).gsub(Result::ESCAPED) { |char| Result.escaped(char) }

    # @api private
    # @return [String] +text+ in valid UTF-8, replacing what can't be converted, so it can be
    #   stored as JSON and +explain+ can't raise on mixed encodings. Binary text, and text in an
    #   encoding Ruby has no converter for (UTF-7, ISO-2022-JP-2), is read as UTF-8 bytes.
    def self.utf8(text)
      return text.b.force_encoding(Encoding::UTF_8).scrub if Result::AS_BYTES.include?(text.encoding)

      text.encode(Encoding::UTF_8, invalid: :replace, undef: :replace)
    rescue EncodingError
      text.b.force_encoding(Encoding::UTF_8).scrub
    end

    # @api private
    # @return [String] +char+ written as an escape: its +dump+ form for ASCII (+\\t+, +\\e+),
    #   +\\uXXXX+ otherwise, or +\\u{XXXXX}+ above U+FFFF so it can't be misread
    def self.escaped(char)
      return char.dump[1..-2] if char.ascii_only?

      char.ord > 0xFFFF ? format("\\u{%X}", char.ord) : format("\\u%04X", char.ord)
    end

    # @api private
    # @return [Array<Entry>] +entries+ as a frozen Array, checked to follow on from each other
    def self.chain!(entries)
      unless entries.is_a?(Array) && entries.all?(Entry)
        raise InvalidAmount, "entries must be an Array of PriceWaterfall::Entry, got #{Conditions::Reason.show(entries)}"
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
  # Encodings whose bytes {Result.utf8} reads as UTF-8 rather than converting.
  Result::AS_BYTES = [Encoding::UTF_8, Encoding::BINARY].freeze
  # Characters {Result#explain} writes as escapes: control characters, line and paragraph
  # separators, and every invisible format character (bidirectional controls,
  # zero-width spaces, tag characters ...) except the three that text needs: the zero-width
  # joiner and non-joiner (emoji, Indic scripts) and the soft hyphen.
  Result::ESCAPED = /[[:cntrl:]\p{Cf}\p{Zl}\p{Zp}&&[^\u00AD\u200C\u200D]]/
end
