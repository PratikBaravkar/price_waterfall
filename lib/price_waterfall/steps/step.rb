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
      # Note recorded when a callable +condition:+ skips the step; a data condition
      # says why instead (+skipped (condition: item.qty 4 < 10)+).
      SKIPPED = "skipped (condition)"
      # Note recorded when a callable +skip_if:+ skips the step.
      SKIPPED_IF = "skipped (skip_if)"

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
        # here means the arguments didn't fit the signature. The step is named as it would have
        # been built ({StepName.utf8}), so +error.step+ matches; a name that isn't text names the class.
        def signature_error(error, name)
          text = StepName.utf8(name)
          return ConfigurationError.new("#{self}: #{error.message}") if text.nil?

          ConfigurationError.new("step #{text.to_sym.inspect}: #{error.message}", step: text.to_sym)
        end

        # Marks the class as abstract. Not inherited, so subclasses can be built.
        def abstract! = (@abstract = true)
      end

      abstract!

      include Skipping

      # @param name [Symbol, String]
      # @param condition [#call, Hash, Boolean, nil] callable +(item, ctx)+, a condition described
      #   in data (see {Conditions::Compiler}), +true+ or +false+; the DSL's +if:+
      # @param skip_if [#call, Hash, Boolean, nil] the same forms as +condition:+; the DSL's +unless:+
      # @param starts_at [Time, String, nil] the step is skipped before this; see {TimeWindow}
      # @param ends_at [Time, String, nil] the step is skipped from this on; see {TimeWindow}
      # @param clock [#call, nil] callable with no arguments returning the current Time, used when
      #   the call is given no +now:+; defaults to +Time.now+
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
      # @param now [Time, nil] the moment to price at, for a time window; +nil+ asks the clock.
      #   Inside a {Pipeline} (or another step's call) the run's moment is used unless one is given;
      #   a step given its own moment still writes reasons as the pipeline does (+hide_values+).
      # @return [Array(Integer, String)] price after this step and the frozen trace note
      # @raise [InvalidAmount] if the price going in or out, a value from user code, or +now+ is
      #   not allowed, or the step's own checks fail unexpectedly; the message names the step
      # @raise [StepError] if user code raises anything, even one of the gem's own errors; the
      #   original exception is the +cause+
      def call(cents, item, ctx, now: nil)
        return evaluate(cents, item, ctx).first(2) if nil.equal?(now) && Run.current

        Run.start(now:, hide_values: Run.hiding_values?) { evaluate(cents, item, ctx).first(2) }
      rescue InvalidAmount => e
        raise if e.step

        raise InvalidAmount.new("step #{name.inspect}: #{e.message}", step: name)
      end

      # @api private
      # Runs the step inside the current {Run}, which {Pipeline#call} or {#call} has started.
      # @return [Array(Integer, String, Boolean)] as {#call}, and whether the step was skipped (see
      #   {Entry#skipped?})
      # @raise (see #call)
      def evaluate(cents, item, ctx)
        Run.current.next_step
        input!(cents)
        note = skip_note(item, ctx)
        return [cents, note, true] if note

        applied(apply(cents, item, ctx))
      rescue StepError
        raise
      rescue StandardError => e
        raise InvalidAmount.new("step #{name.inspect}: #{describe_error(e)}", step: name)
      end

      private

      def build_name(name) = StepName.check!(name, ConfigurationError, "step name")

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
                                  "got #{Conditions::Reason.show(value)}"
      end

      def condition?(value) = !value.is_a?(Builtin) || value.is_a?(Conditions::Compiled)

      def callable_condition(value, label)
        Resolver.build(value)
      rescue ConfigurationError => e
        raise ConfigurationError, "#{label}: #{e.message}"
      end

      # @return [Array(Integer, String), Array(Integer, String, Boolean)] the new price and note, and
      #   +true+ when the step had nothing to apply (see {#skip})
      def apply(_cents, _item, _ctx)
        raise NotImplementedError, "#{self.class} must implement #apply"
      end

      # @return [Array(Integer, String, Boolean)] what {#apply} gave, checked, with a frozen note
      def applied((after, note, skipped))
        [cents!(after, "result"), note.frozen? ? note : note.dup.freeze, skipped == true]
      end

      # @return [Array(Integer, String, true)] the price unchanged, recorded as skipped:
      #   +skipped (reason)+
      def skip(cents, reason) = [cents, "skipped (#{reason})", true]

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
