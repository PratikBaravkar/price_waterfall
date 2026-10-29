# frozen_string_literal: true

module PriceWaterfall
  # Wraps an exception raised inside user-supplied code (a callable or block) so the failing
  # step is named in the message and in {Error#step}. The original exception is available as
  # +cause+; Ruby sets it automatically when a StepError is raised inside the +rescue+ that
  # caught the original.
  class StepError < Error; end
end
