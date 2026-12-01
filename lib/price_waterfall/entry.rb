# frozen_string_literal: true

module PriceWaterfall
  # One line of a price's trace: which step ran, the price before and after it, and the step's note
  # (+"-460 (10%)"+, +"skipped (qty 4 below 10)"+). Frozen, so a {Result} can be shared and stored.
  # The step name (see {StepName}) and note are kept in UTF-8, so {Result#to_h} can always be
  # written as JSON.
  #
  # @!attribute [r] step
  #   @return [Symbol] the step's name
  # @!attribute [r] before
  #   @return [Integer] price going into the step, in cents
  # @!attribute [r] after
  #   @return [Integer] price coming out of the step, in cents
  # @!attribute [r] note
  #   @return [String] the step's frozen trace note
  # @!attribute [r] skipped
  #   @return [Boolean] whether the step was skipped (see {#skipped?})
  Entry = Data.define(:step, :before, :after, :note, :skipped) do
    # @param step [Symbol, String] the step's name
    # @param before [Integer] price going in, in cents
    # @param after [Integer] price coming out, in cents
    # @param note [String] the step's trace note
    # @param delta [Integer, nil] optional, as {#to_h} writes it; checked to be +after - before+, so
    #   a stored entry can be read back and a changed one is caught
    # @param skipped [Boolean] whether the step was skipped; a skipped step leaves the price as it was
    # @raise [InvalidAmount] if a price is not a non-negative Integer, +step+ / +note+ is invalid,
    #   +delta+ is not an Integer or doesn't match, or +skipped+ is not true or false, or is true
    #   while the price changed
    def initialize(step:, before:, after:, note:, delta: nil, skipped: false)
      raise InvalidAmount, "entry note must be a String, got #{Conditions::Reason.show(note)}" unless note.is_a?(String)

      step = StepName.check!(step, InvalidAmount, "entry step")
      super(step:, before: Steps::Cents.check!(before, "entry before"),
            after: Steps::Cents.check!(after, "entry after"), note: -Result.utf8(note), skipped:)
      Entry.check_delta!(step, delta, after - before) unless delta.nil?
      Entry.check_skipped!(step, skipped, after - before)
    end

    # @api private
    # @raise [InvalidAmount] unless +skipped+ is true or false, and false when the price changed
    def self.check_skipped!(step, skipped, change)
      unless [true, false].include?(skipped)
        raise InvalidAmount, "entry #{step.inspect} skipped must be true or false, got #{Conditions::Reason.show(skipped)}"
      end
      return unless skipped && !change.zero?

      raise InvalidAmount, "entry #{step.inspect} is skipped but changed the price by #{change}"
    end

    # @api private
    # @raise [InvalidAmount] unless +delta+ is an Integer equal to +change+
    def self.check_delta!(step, delta, change)
      unless delta.is_a?(Integer)
        raise InvalidAmount, "entry #{step.inspect} delta must be an Integer, got #{Conditions::Reason.show(delta)}"
      end
      return if delta == change

      raise InvalidAmount, "entry #{step.inspect} delta #{delta} doesn't match after - before (#{change})"
    end

    # Reads an entry back from {#to_h}, with Symbol or String keys (as JSON gives them).
    #
    # @param data [Hash] +step+, +before+, +after+, +note+, and optionally +delta+ and +skipped+
    #   (+false+ when missing)
    # @param at [String] where the entry is, for error messages
    # @return [Entry]
    # @raise [InvalidAmount] if +data+ is not such a Hash, or its values are invalid
    # @example
    #   Entry.from_h({ "step" => "base", "before" => 0, "after" => 4599, "delta" => 4599, "note" => "base" })
    def self.from_h(data, at: "entry")
      fields = Result.fields(data, %i[step before after delta note skipped], at)
      missing = %i[step before after note] - fields.keys
      raise InvalidAmount, "#{at}: missing #{missing.join(", ")}" unless missing.empty?

      new(**fields)
    end

    # Ruby 3.2's +Data#with+ skips +initialize+; build through +new+ so it is validated too.
    #
    # @param changes [Hash] new values for any of +step+, +before+, +after+, +note+ and +skipped+
    # @return [Entry]
    # @raise [InvalidAmount] if the result is invalid, or +changes+ names anything else (+delta+ is
    #   worked out from +before+ and +after+). A skipped entry stays skipped, so changing its price
    #   also needs +skipped: false+
    def with(**changes)
      unknown = changes.keys - Entry.members
      unless unknown.empty?
        raise InvalidAmount, "entry can't change #{unknown.join(", ")}; change step, before, after, note or skipped"
      end

      self.class.new(step:, before:, after:, note:, skipped:, **changes)
    end

    # Whether the step was skipped and left the price as it was: by its time window, +condition:+
    # or +skip_if:+, or because it had nothing to apply (no value, a share that rounds to 0 cents,
    # an override with no price). Recorded by the step, so it never depends on the note's wording.
    #
    # @return [Boolean]
    def skipped? = skipped

    # @return [Integer] +after - before+: negative for a discount, positive for a surcharge
    def delta = after - before

    # @yieldparam key [Symbol]
    # @yieldparam value [Object]
    # @return [Hash{Symbol => Object}] +step+, +before+, +after+, +delta+, +note+ and +skipped+,
    #   mapped by the block like +Hash#to_h+ when one is given
    def to_h(&) = { step:, before:, after:, delta:, note:, skipped: }.to_h(&)
  end
end
