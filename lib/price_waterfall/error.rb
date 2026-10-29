# frozen_string_literal: true

module PriceWaterfall
  # Base class for every error raised by the gem, so callers can rescue them all at once.
  # Errors raised by or inside a step carry the step's name in {#step}.
  #
  # @example
  #   begin
  #     pricing.call(item, ctx)
  #   rescue PriceWaterfall::Error => e
  #     logger.warn("#{e.step}: #{e.message}")
  #   end
  class Error < StandardError
    # @return [Symbol, nil] name of the step the error belongs to, if any
    attr_reader :step

    # @param message [String, nil]
    # @param step [Symbol, nil] name of the step the error belongs to
    def initialize(message = nil, step: nil)
      @step = step
      super(message)
    end
  end
end
