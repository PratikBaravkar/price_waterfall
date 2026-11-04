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
    # @raise [InvalidAmount] unless +step+ follows {StepName}
    def self.step_name(step)
      problem = StepName.problem(step)
      return step.to_sym unless problem

      raise InvalidAmount, "entry step #{problem}, got #{step.inspect}"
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
