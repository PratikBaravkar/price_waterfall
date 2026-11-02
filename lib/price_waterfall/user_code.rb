# frozen_string_literal: true

module PriceWaterfall
  # @api private
  # Marks the gem's own resolvers and compiled conditions. A step runs these without blaming user
  # code: an error from one of them is the gem's ({InvalidAmount}), not a {StepError}. Registered
  # sources and operators inside them still run through {UserCode}.
  module Builtin; end

  # @api private
  # Runs a callable registered by the app (a value source or operator) from inside the gem's own
  # code, so a step can still report what it raised as a {StepError}.
  module UserCode
    # Raised by {UserCode.call} when the callable raises; the original exception is its +cause+.
    class Failed < StandardError; end

    # Runs a step's resolver, condition or clock. Anything user code raises (the callable itself,
    # or a registered source or operator inside the gem's own resolvers) becomes a {StepError}
    # naming the step; an error from the gem's own code is raised as it is.
    #
    # @param callable [#call]
    # @param step [Symbol] the step's name
    # @return [Object] whatever +callable+ returns
    # @raise [StepError] if user code raised; its +cause+ is the original exception
    def self.invoke(callable, step, *)
      callable.call(*)
    rescue Failed => e
      raise step_error(e.cause, step), cause: e.cause
    rescue StandardError => e
      raise if callable.is_a?(Builtin)

      raise step_error(e, step)
    end

    # @return [StepError]
    def self.step_error(error, step)
      StepError.new("step #{step.inspect} failed: #{error.class}: #{error.message}", step:)
    end
    private_class_method :step_error

    # @param callable [#call]
    # @return [Object] whatever +callable+ returns
    # @raise [Failed] if +callable+ raises
    def self.call(callable, *)
      callable.call(*)
    rescue StandardError => e
      raise Failed, "#{e.class}: #{e.message}"
    end
  end
end
