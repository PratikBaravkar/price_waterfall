# frozen_string_literal: true

module PriceWaterfall
  # @api private
  # Marks the gem's own resolvers and compiled conditions. A step runs these without blaming user
  # code: an error from one of them is the gem's ({InvalidAmount}), not a {StepError}. User code
  # inside them (registered sources and operators, Ruby callables in a description) still runs
  # through {UserCode.call}.
  module Builtin; end

  # @api private
  # Tells errors from user code apart from the gem's own. {UserCode.call} records each exception
  # raised by user code and lets it through unchanged, so a compiled condition or resolver called
  # directly raises the original exception, while a step can still report it as a {StepError}.
  module UserCode
    # Exceptions raised by user code, held weakly so they are not kept alive. Shared by all threads:
    # each entry is written once, by the thread that raised it, before anything reads it, which is
    # safe under MRI's global VM lock (the Rubies CI runs). Wrapping the exception instead would
    # change its class for callers outside a step.
    RAISED = ObjectSpace::WeakMap.new

    # Runs a step's resolver, condition or clock. Anything user code raises (the callable itself,
    # or user code inside the gem's own resolvers) becomes a {StepError} naming the step; an error
    # from the gem's own code is raised as it is.
    #
    # @param callable [#call]
    # @param step [Symbol] the step's name
    # @param via [Symbol] the method to call: +:call+, or +:check+ for a compiled condition's reason
    # @return [Object] whatever +callable+ returns
    # @raise [StepError] if user code raised; its +cause+ is the original exception
    def self.invoke(callable, step, *, via: :call)
      callable.public_send(via, *)
    rescue StandardError => e
      raise unless RAISED.key?(e) || !callable.is_a?(Builtin)

      raise StepError.new("step #{step.inspect} failed: #{e.class}: #{e.message}", step:)
    end

    # Runs user code from inside the gem's own code.
    #
    # @param callable [#call]
    # @return [Object] whatever +callable+ returns
    # @raise [StandardError] whatever +callable+ raises, unchanged
    def self.call(callable, *)
      callable.call(*)
    rescue StandardError => e
      RAISED[e] = true
      raise
    end

    # Runs a Ruby callable given inside a description (a +key:+ or a condition operand) as user code.
    class Callable
      include Builtin

      # @return [#call] the callable as given
      attr_reader :callable

      # @param callable [#call] a callable taking +(item, ctx)+
      def initialize(callable)
        @callable = callable
        freeze
      end

      # @param item [Object]
      # @param ctx [Object]
      # @return [Object] whatever the callable returns
      def call(item, ctx) = UserCode.call(callable, item, ctx)

      # @return [String] how a trace names a callable
      def label = "callable"
    end
  end
end
