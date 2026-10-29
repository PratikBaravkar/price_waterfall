# frozen_string_literal: true

module PriceWaterfall
  # Step classes. Each takes the running price in cents and returns the new price and a trace note.
  module Steps
    # Abstract base for all steps: holds the name and the +condition:+ / +skip_if:+ resolvers (what
    # the DSL calls +if:+ / +unless:+), skips the step when they say so, checks the price going in
    # and coming out, and names the step in every error.
    #
    # Errors are handled at two boundaries, building and running. Whatever goes wrong there comes
    # out as a {PriceWaterfall::Error} carrying the step's name: {ConfigurationError} while
    # building, {InvalidAmount} while running, {StepError} when user code raised.
    #
    # Steps are frozen on creation and keep no state between calls, so they are thread-safe.
    class Step
      # Note recorded when +condition:+ / +skip_if:+ skips the step.
      SKIPPED = "skipped (condition)"

      # @return [Symbol]
      attr_reader :name
      # @return [#call, nil] the step runs only when this returns a truthy value
      attr_reader :condition
      # @return [#call, nil] the step is skipped when this returns a truthy value
      attr_reader :skip_if

      class << self
        # Builds the step and freezes it.
        # @return [Step]
        # @raise [ConfigurationError] if the class is abstract, or the arguments don't fit it (an
        #   unknown or missing keyword, too many arguments)
        def new(*args, **options, &)
          raise ConfigurationError, "#{self} is abstract; build one of its subclasses" if abstract?

          begin
            super.freeze
          rescue ArgumentError => e
            raise signature_error(e, args.first)
          end
        end

        # @return [Boolean] whether this class only exists to be subclassed
        def abstract? = @abstract == true

        private

        # Anything raised inside +initialize+ is already a ConfigurationError, so an ArgumentError
        # here means the arguments didn't fit the signature.
        def signature_error(error, name)
          named = name.is_a?(Symbol) || name.is_a?(String)
          label = named ? "step #{name.to_sym.inspect}" : to_s
          ConfigurationError.new("#{label}: #{error.message}", step: named ? name.to_sym : nil)
        rescue StandardError
          ConfigurationError.new("#{self}: #{error.message}")
        end

        # Marks the class as abstract. Not inherited, so subclasses can be built.
        def abstract! = (@abstract = true)
      end

      abstract!

      # @param name [Symbol, String]
      # @param condition [#call, Boolean, nil] callable +(item, ctx)+, +true+ or +false+; the DSL's +if:+
      # @param skip_if [#call, Boolean, nil] callable +(item, ctx)+, +true+ or +false+; the DSL's +unless:+
      # @raise [ConfigurationError] if +name+ is not a non-empty Symbol or String, or a condition
      #   is not a callable taking +(item, ctx)+, +true+, +false+ or +nil+
      def initialize(name, condition: nil, skip_if: nil)
        @name = build_name(name)
        configure do
          @condition = build_condition(condition, "condition:")
          @skip_if = build_condition(skip_if, "skip_if:")
        end
      end

      # Runs the step.
      #
      # @param cents [Integer] price before this step
      # @param item [Object] the item being priced, passed to callables
      # @param ctx [Object] the pricing context, passed to callables
      # @return [Array(Integer, String)] price after this step and the frozen trace note
      # @raise [InvalidAmount] if the price going in or out, or a value from user code, is not
      #   allowed, or the step's own checks fail unexpectedly; the message names the step
      # @raise [StepError] if user code raises anything, even one of the gem's own errors; the
      #   original exception is the +cause+
      def call(cents, item, ctx)
        input!(cents)
        return [cents, SKIPPED] unless active?(item, ctx)

        after, note = apply(cents, item, ctx)
        [cents!(after, "result"), note.frozen? ? note : note.dup.freeze]
      rescue StepError
        raise
      rescue StandardError => e
        raise InvalidAmount.new("step #{name.inspect}: #{describe_error(e)}", step: name)
      end

      private

      def build_name(name)
        return name.to_sym if (name.is_a?(Symbol) || name.is_a?(String)) && !name.to_s.strip.empty?

        raise ConfigurationError, "step name must be a non-blank Symbol or String, got #{name.inspect}"
      rescue ConfigurationError
        raise
      rescue StandardError => e
        raise ConfigurationError, "step name is invalid: #{e.class}: #{e.message}"
      end

      # Only callables and booleans are accepted, so a typo such as +condition: :premium?+ or
      # +condition: "false"+ fails at build time instead of being truthy for everyone.
      def build_condition(value, label)
        return nil if value.nil?
        return Values::Literal.new(value) if [true, false].include?(value)
        return Resolver.build(value) if value.respond_to?(:call) && !value.is_a?(Values::Literal)

        raise ConfigurationError, "#{label} must be a callable (item, ctx), true or false, got #{value.inspect}"
      end

      def active?(item, ctx)
        return false if condition && !invoke(condition, item, ctx)

        !(skip_if && invoke(skip_if, item, ctx))
      end

      # @return [Array(Integer, String)]
      def apply(_cents, _item, _ctx)
        raise NotImplementedError, "#{self.class} must implement #apply"
      end

      # Calls user code, wrapping anything it raises in StepError naming this step.
      def invoke(callable, *)
        callable.call(*)
      rescue StandardError => e
        raise StepError.new("step #{name.inspect} failed: #{e.class}: #{e.message}", step: name)
      end

      # Runs build-time checks, reporting any problem as a ConfigurationError naming the step.
      def configure
        yield
      rescue StandardError => e
        raise ConfigurationError.new("step #{name.inspect}: #{describe_error(e)}", step: name)
      end

      # The gem's own errors already read well; anything else gets its class name.
      def describe_error(error) = error.is_a?(Error) ? error.message : "#{error.class}: #{error.message}"

      # Checks the price going in; {Base} ignores it and overrides this.
      def input!(cents) = cents!(cents, "input price")

      def cents!(value, label)
        return value if value.is_a?(Integer) && !value.negative?

        raise InvalidAmount, "#{label} must be a non-negative Integer of cents, got #{value.class} " \
                             "#{value.inspect}#{conversion_hint(value)}"
      end

      def conversion_hint(value)
        decimal = value.is_a?(Float) || value.is_a?(String) || (defined?(BigDecimal) && value.is_a?(BigDecimal))
        return "" unless decimal

        "; convert to Integer cents first (e.g. 45.99 -> 4599)"
      end
    end
  end
end
