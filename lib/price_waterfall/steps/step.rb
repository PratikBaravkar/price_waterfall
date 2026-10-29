# frozen_string_literal: true

module PriceWaterfall
  # Step classes. Each takes the running price in cents and returns the new price and a trace note.
  module Steps
    # Abstract base for all steps: holds the name and the +if:+ / +unless:+ conditions, skips the
    # step when they say so, checks the result and names the step in every error.
    #
    # Steps are frozen on creation and keep no state between calls, so they are thread-safe.
    class Step
      # Note recorded when +if:+ / +unless:+ skips the step.
      SKIPPED = "skipped (condition)"

      # @return [Symbol]
      attr_reader :name
      # @return [#call, nil] resolver for +if:+; the step runs only when it returns a truthy value
      attr_reader :condition
      # @return [#call, nil] resolver for +unless:+; the step is skipped when it returns a truthy value
      attr_reader :skip_if

      # Builds the step and freezes it.
      # @return [Step]
      def self.new(...) = super.freeze

      # @param name [Symbol, String]
      # @param condition [#call, Object, nil] +if:+ as a callable +(item, ctx)+ or a literal
      # @param skip_if [#call, Object, nil] +unless:+ as a callable +(item, ctx)+ or a literal
      # @raise [ConfigurationError] if +name+ is not a non-empty Symbol or String
      def initialize(name, condition: nil, skip_if: nil)
        unless (name.is_a?(Symbol) || name.is_a?(String)) && !name.empty?
          raise ConfigurationError, "step name must be a non-empty Symbol or String, got #{name.inspect}"
        end

        @name = name.to_sym
        @condition = condition.nil? ? nil : Resolver.build(condition)
        @skip_if = skip_if.nil? ? nil : Resolver.build(skip_if)
      end

      # Runs the step.
      #
      # @param cents [Integer] price before this step
      # @param item [Object] the item being priced, passed to callables
      # @param ctx [Object] the pricing context, passed to callables
      # @return [Array(Integer, String)] price after this step and the trace note
      # @raise [InvalidAmount] if an input or the result is not allowed; the message names the step
      # @raise [StepError] if user code raises; the original exception is the +cause+
      def call(cents, item, ctx)
        return [cents, SKIPPED] unless active?(item, ctx)

        after, note = apply(cents, item, ctx)
        [cents!(after, "result"), note]
      rescue InvalidAmount => e
        raise InvalidAmount, "step #{name.inspect}: #{e.message}"
      rescue Error
        raise
      rescue StandardError => e
        raise StepError.new("step #{name.inspect} failed: #{e.class}: #{e.message}", step: name)
      end

      private

      def active?(item, ctx)
        return false if condition && !condition.call(item, ctx)

        !(skip_if && skip_if.call(item, ctx))
      end

      # @return [Array(Integer, String)]
      def apply(_cents, _item, _ctx)
        raise NotImplementedError, "#{self.class} must implement #apply"
      end

      def cents!(value, label)
        return value if value.is_a?(Integer) && !value.negative?

        raise InvalidAmount, "#{label} must be a non-negative Integer of cents, got #{value.class} " \
                             "#{value.inspect}#{conversion_hint(value)}"
      end

      def conversion_hint(value)
        decimal = value.is_a?(Float) || value.is_a?(String) || (defined?(BigDecimal) && value.is_a?(BigDecimal))
        return "" unless decimal

        "; convert to Integer cents first, e.g. (price * 100).round.to_i"
      end
    end
  end
end
