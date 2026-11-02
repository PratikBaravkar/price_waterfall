# frozen_string_literal: true

module PriceWaterfall
  # Step classes. Each takes the running price in cents and returns the new price and a trace note.
  module Steps
    # Abstract base for all steps: holds the name, the +condition:+ / +skip_if:+ conditions (what
    # the DSL calls +if:+ / +unless:+) and the optional time window, skips the step when they say
    # so, checks the price going in and coming out, and names the step in every error.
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
      # @return [TimeWindow, nil] when the step is active; +nil+ when it always is
      attr_reader :window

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
      # @param condition [#call, Hash, Boolean, nil] callable +(item, ctx)+, a condition described
      #   in data (see {Conditions::Compiler}), +true+ or +false+; the DSL's +if:+
      # @param skip_if [#call, Hash, Boolean, nil] the same forms as +condition:+; the DSL's +unless:+
      # @param starts_at [Time, String, nil] the step is skipped before this; see {TimeWindow}
      # @param ends_at [Time, String, nil] the step is skipped from this on; see {TimeWindow}
      # @param clock [#call, nil] callable with no arguments returning the current Time, used when
      #   the context has no +:now+; defaults to +Time.now+
      # @param sources [Hash{Symbol, String => #call}] value sources that data may name with
      #   +{ source: "name" }+, each a callable +(item, ctx)+
      # @param operators [Hash{Symbol, String => #call}] operators that data conditions may name
      #   with +op: "name"+, each a callable +(value, arg)+
      # @raise [ConfigurationError] if +name+ is blank, a condition or time is invalid, or
      #   +sources:+ / +operators:+ is not a Hash or registers a name twice
      def initialize(name, condition: nil, skip_if: nil, starts_at: nil, ends_at: nil, clock: nil,
                     sources: {}, operators: {})
        @name = build_name(name)
        configure do
          @sources = Registered.table(sources, "sources")
          operators = Registered.table(operators, "operators")
          @condition = build_condition(condition, "condition", operators)
          @skip_if = build_condition(skip_if, "skip_if", operators)
          @window = TimeWindow.build(starts_at:, ends_at:, clock:)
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
        note = skip_note(item, ctx)
        return [cents, note] if note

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

      # @return [Hash] the registered sources, used while subclasses build their inputs
      attr_reader :sources

      # Only callables, data conditions and booleans are accepted, so a typo such as
      # +condition: :premium?+ or +condition: "false"+ fails at build time instead of being truthy
      # for everyone. The gem's value resolvers are callables but not conditions, so they are
      # rejected too; compiled conditions are accepted.
      def build_condition(value, label, operators)
        return nil if value.nil?
        return Values::Literal.new(value) if [true, false].include?(value)
        return Conditions::Compiler.compile(value, at: label, sources:, operators:) if value.is_a?(Hash)
        return callable_condition(value, label) if value.respond_to?(:call) && condition?(value)

        raise ConfigurationError, "#{label}: must be a callable (item, ctx), a condition Hash, true or false, " \
                                  "got #{value.inspect}"
      end

      def condition?(value) = !value.is_a?(Builtin) || value.is_a?(Conditions::Compiled)

      def callable_condition(value, label)
        Resolver.build(value)
      rescue ConfigurationError => e
        raise ConfigurationError, "#{label}: #{e.message}"
      end

      # @return [String, nil] why the step is skipped, or +nil+ when it runs
      def skip_note(item, ctx)
        window_note(ctx) || (active?(item, ctx) ? nil : SKIPPED)
      end

      def window_note(ctx)
        window&.skip_note(window.now_from(ctx) || invoke(window.clock))
      end

      def active?(item, ctx)
        return false if condition && !invoke(condition, item, ctx)

        !(skip_if && invoke(skip_if, item, ctx))
      end

      # @return [Array(Integer, String)]
      def apply(_cents, _item, _ctx)
        raise NotImplementedError, "#{self.class} must implement #apply"
      end

      # Calls a resolver, condition or clock; see {UserCode.invoke}. An error from the gem's own code
      # is left for {#call} to report as InvalidAmount.
      def invoke(callable, *) = UserCode.invoke(callable, name, *)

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

      def cents!(value, label) = Cents.check!(value, label)
    end
  end
end
