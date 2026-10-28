# frozen_string_literal: true

module PriceWaterfall
  # Base class for every error raised by the gem.
  class Error < StandardError; end

  # Raised at define time when a pipeline is set up incorrectly.
  class ConfigurationError < Error; end

  # Raised at call time when a step produces or receives an amount that is not allowed.
  class InvalidAmount < Error; end

  # Wraps an exception raised inside user-supplied code; the original is available as #cause.
  class StepError < Error
    attr_reader :step

    def initialize(message = nil, step: nil)
      @step = step
      super(message)
    end
  end
end
