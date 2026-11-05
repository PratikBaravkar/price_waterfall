# frozen_string_literal: true

module PriceWaterfall
  # One line of a price's trace: which step ran, the price before and after it, and the step's note
  # (+"-460 (10%)"+, +"skipped (qty 4 below 10)"+). Frozen, so a {Result} can be shared and stored.
  # The step name and note are kept in UTF-8 (converted if needed), so {Result#to_h} can always
  # be written as JSON.
  #
  # @!attribute [r] step
  #   @return [Symbol] the step's name
  # @!attribute [r] before
  #   @return [Integer] price going into the step, in cents
  # @!attribute [r] after
  #   @return [Integer] price coming out of the step, in cents
  # @!attribute [r] note
  #   @return [String] the step's frozen trace note
  Entry = Data.define(:step, :before, :after, :note) do
    # @param step [Symbol, String] the step's name
    # @param before [Integer] price going in, in cents
    # @param after [Integer] price coming out, in cents
    # @param note [String] the step's trace note
    # @param delta [Integer, nil] optional, as {#to_h} writes it; checked to be +after - before+, so
    #   a stored entry can be read back and a changed one is caught
    # @raise [InvalidAmount] if a price is not a non-negative Integer, +step+ / +note+ is invalid,
    #   or +delta+ is not an Integer or doesn't match
    def initialize(step:, before:, after:, note:, delta: nil)
      raise InvalidAmount, "entry note must be a String, got #{Conditions::Reason.show(note)}" unless note.is_a?(String)

      step = Result.utf8(step.to_s) if step.is_a?(Symbol) || step.is_a?(String)
      step = StepName.check!(step, InvalidAmount, "entry step")
      super(step:, before: Steps::Cents.check!(before, "entry before"),
            after: Steps::Cents.check!(after, "entry after"), note: -Result.utf8(note))
      Entry.check_delta!(step, delta, after - before) unless delta.nil?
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
    # @param data [Hash] +step+, +before+, +after+, +note+ and optionally +delta+
    # @param at [String] where the entry is, for error messages
    # @return [Entry]
    # @raise [InvalidAmount] if +data+ is not such a Hash, or its values are invalid
    # @example
    #   Entry.from_h({ "step" => "base", "before" => 0, "after" => 4599, "delta" => 4599, "note" => "base" })
    def self.from_h(data, at: "entry")
      fields = Result.fields(data, %i[step before after delta note], at)
      missing = %i[step before after note] - fields.keys
      raise InvalidAmount, "#{at}: missing #{missing.join(", ")}" unless missing.empty?

      new(**fields)
    end

    # Ruby 3.2's +Data#with+ skips +initialize+; build through +new+ so it is validated too.
    #
    # @param changes [Hash] new values for any of +step+, +before+, +after+ and +note+
    # @return [Entry]
    # @raise [InvalidAmount] if the result is invalid, or +changes+ names anything else (+delta+ is
    #   worked out from +before+ and +after+)
    def with(**changes)
      unknown = changes.keys - Entry.members
      unless unknown.empty?
        raise InvalidAmount, "entry can't change #{unknown.join(", ")}; change step, before, after or note"
      end

      self.class.new(step:, before:, after:, note:, **changes)
    end

    # @return [Integer] +after - before+: negative for a discount, positive for a surcharge
    def delta = after - before

    # @yieldparam key [Symbol]
    # @yieldparam value [Object]
    # @return [Hash{Symbol => Object}] +step+, +before+, +after+, +delta+ and +note+, mapped by the
    #   block like +Hash#to_h+ when one is given
    def to_h(&) = { step:, before:, after:, delta:, note: }.to_h(&)
  end
end
