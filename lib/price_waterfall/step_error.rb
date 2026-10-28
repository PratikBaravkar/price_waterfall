# frozen_string_literal: true

module PriceWaterfall
  # Wraps an exception raised inside user-supplied code (a callable or block) so the failing
  # step is named. The original exception is available as {#cause}; Ruby sets +cause+
  # automatically when a StepError is raised inside the +rescue+ that caught the original.
  class StepError < Error
    # @return [Symbol, nil] name of the step whose user code raised
    attr_reader :step

    # @param message [String, nil]
    # @param step [Symbol, nil] name of the failing step
    def initialize(message = nil, step: nil)
      @step = step
      super(message)
    end
  end
end
