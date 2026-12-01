# frozen_string_literal: true

module PriceWaterfall
  # @api private
  # Builds a pipeline from rules written as data: a Hash with +version+ and +steps+, as parsed
  # from JSON or YAML or read from a database (see {PriceWaterfall.load}). Each step entry goes
  # through the same {Builder} methods as the DSL ({StepEntry}), so both share every check.
  #
  # Every problem is collected with where it is (+steps[3].if.all[0]+), so {PriceWaterfall.validate}
  # can list them all for an admin form; {PriceWaterfall.load} raises the first. Each step reports
  # its first problem, as building it stops there.
  class Loader
    # @return [String, nil] the config's +version+
    attr_reader :version

    # @param config [Hash] +version+ (optional) and +steps+, with String or Symbol keys
    # @param registry [Registry, nil] custom step types, sources and operators the config may name
    # @param clock [#call, nil] clock for time-limited steps, already checked
    # @raise [ConfigurationError] if +registry+ is not a {Registry}, or +clock+ is not a clock
    def initialize(config, registry: nil, clock: nil)
      @registry = Registry.check!(registry) || Registry.new
      @problems = Problems.new
      @built = {}
      @types = []
      fields = @problems.attempt("config") { Keys.read(hash!(config), %i[version steps], "config") }
      read(fields, clock) if fields
    end

    # @return [Array<Problem>] everything wrong with the config, in the order found
    def problems = @problems.to_a

    # @param hide_values [Boolean] see {Pipeline#initialize}
    # @return [Pipeline] frozen
    # @raise [ConfigurationError] naming the first problem and where it is
    def pipeline(hide_values: false)
      @problems.raise_first!
      Pipeline.new(@built.values, version:, hide_values:)
    end

    private

    def read(fields, clock)
      @version = @problems.attempt("version") { version!(fields[:version]) }
      return @problems.add("steps", "missing") unless fields.key?(:steps)

      builder = Builder.new(sources: @registry.sources, operators: @registry.operators, clock:)
      read_steps(fields[:steps], StepEntry.new(builder, @registry))
    end

    def read_steps(steps, reader)
      unless steps.is_a?(Array) && !steps.empty?
        return @problems.add("steps", "must be a non-empty list of steps, got #{Conditions::Reason.show(steps)}")
      end

      steps.each_with_index { |entry, index| read_step(reader, entry, index) }
      Order.check(@types, @built, @problems)
    end

    def read_step(reader, entry, index)
      at = "steps[#{index}]"
      type = @types[index] = @problems.attempt(at) { reader.type!(entry, at) }
      fields = type && @problems.attempt(at) { reader.fields!(entry, type, at) }
      step = fields && @problems.attempt(at) { reader.build(type, fields) }
      @built[index] = step if step
    end

    def hash!(config)
      return config if config.is_a?(Hash)

      raise ConfigurationError, "config: must be a Hash, got #{Conditions::Reason.show(config)}"
    end

    def version!(version)
      Result.version(version)
    rescue ConfigurationError => e
      raise ConfigurationError, e.message.delete_prefix("version ")
    end
  end
end
