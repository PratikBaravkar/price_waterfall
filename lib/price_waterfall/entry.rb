# frozen_string_literal: true

module PriceWaterfall
  # One line of a price's trace: which step ran, the price before and after it, and the step's note
  # (+"-460 (10%)"+, +"skipped (qty 4 below 10)"+). Frozen, so a {Result} can be shared and stored.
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
    # @raise [InvalidAmount] if a price is not a non-negative Integer, or +step+ / +note+ is invalid
    def initialize(step:, before:, after:, note:)
      raise InvalidAmount, "entry note must be a String, got #{note.inspect}" unless note.is_a?(String)

      super(step: Entry.step_name(step), before: Steps::Cents.check!(before, "entry before"),
            after: Steps::Cents.check!(after, "entry after"), note: note.frozen? ? note : note.dup.freeze)
    end

    # @api private
    # @return [Symbol]
    # @raise [InvalidAmount] unless +step+ is a non-blank Symbol or String with a valid encoding
    def self.step_name(step)
      text = step.is_a?(Symbol) ? step.name : step
      return text.to_sym if text.is_a?(String) && text.valid_encoding? && !text.strip.empty?

      raise InvalidAmount, "entry step must be a non-blank Symbol or String with a valid encoding, got #{step.inspect}"
    end

    # Ruby 3.2's +Data#with+ skips +initialize+; build through +new+ so it is validated too.
    #
    # @param changes [Hash] new values for any of the attributes
    # @return [Entry]
    # @raise [InvalidAmount] if the result is invalid
    def with(**changes) = self.class.new(**to_h.except(:delta), **changes)

    # @return [Integer] +after - before+: negative for a discount, positive for a surcharge
    def delta = after - before

    # @return [Hash{Symbol => Object}] +step+, +before+, +after+, +delta+ and +note+
    def to_h = { step:, before:, after:, delta:, note: }
  end
end
