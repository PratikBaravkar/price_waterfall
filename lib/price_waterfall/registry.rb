# frozen_string_literal: true

module PriceWaterfall
  # What rules written as data may use beyond the built-ins: custom step types, value sources and
  # condition operators, each a callable registered in Ruby by name. Data can only name what is
  # registered here, so a config edited in an admin form can't run any other code.
  #
  # There is no global registry: pass one to {PriceWaterfall.load} (or {PriceWaterfall.define}), so
  # apps, tenants and tests never affect each other. It is frozen once a pipeline is built from it.
  #
  # @example
  #   registry = PriceWaterfall::Registry.new
  #   registry.step(:min_margin) { |cents, item, _ctx, _params| [[cents, item[:cost_cents]].max, "floor at cost"] }
  #   registry.operator(:is_vip) { |customer, _arg| customer[:vip] }
  #   registry.source(:contract_price) { |item, ctx| ctx.dig(:contracts, item[:sku]) }
  class Registry
    # Step types data can name without registering them.
    BUILT_IN_STEPS = %i[base override percent surcharge amount tiered rounding].freeze
    # Condition keys data uses for the built-in tests, which a registered operator can't share.
    BUILT_IN_OPERATORS = (Conditions::Comparison::OPERATORS + %i[all any not]).freeze
    # For each kind: the names it can't use and the arguments its callables take.
    KINDS = {
      step: [BUILT_IN_STEPS, 4, "(cents, item, ctx, params)"], source: [[], 2, "(item, ctx)"],
      operator: [BUILT_IN_OPERATORS, 2, "(value, arg)"]
    }.freeze

    def initialize
      @tables = { step: {}, source: {}, operator: {} }
    end

    # @api private
    # @param registry [Object] a +registry:+ argument
    # @return [Registry, nil] +registry+
    # @raise [ConfigurationError] unless it is a Registry or +nil+
    def self.check!(registry)
      return registry if registry.nil? || registry.is_a?(Registry)

      raise ConfigurationError, "registry: must be a PriceWaterfall::Registry, got #{Conditions::Reason.show(registry)}"
    end

    # A copy has tables of its own, unfrozen, so it can be added to without changing the original.
    def initialize_copy(original)
      super
      @tables = @tables.transform_values(&:dup)
    end

    # Registers a step type, named in data as +{ "type": "min_margin" }+. The entry's other keys
    # (beyond +type+, +name+, +if+, +unless+, +starts_at+ and +ends_at+) are passed as +params+, a
    # frozen Hash with Symbol keys.
    #
    # @param name [Symbol, String]
    # @param callable [#call, nil] taking +(cents, item, ctx, params)+ and returning
    #   +[new_cents, note]+; or give a block
    # @return [self]
    # @raise [ConfigurationError] if the name is invalid, built in or already registered, the
    #   callable can't take those arguments, or the registry is frozen
    def step(name, callable = nil, &) = add(:step, name, callable, &)

    # Registers a value source, named in data as +{ "source": "contract_price" }+.
    #
    # @param name [Symbol, String]
    # @param callable [#call, nil] taking +(item, ctx)+; or give a block
    # @return [self]
    # @raise (see #step)
    def source(name, callable = nil, &) = add(:source, name, callable, &)

    # Registers a condition operator, named in data as +{ "ctx": "customer", "op": "is_vip" }+.
    #
    # @param name [Symbol, String]
    # @param callable [#call, nil] taking +(value, arg)+; or give a block
    # @return [self]
    # @raise (see #step)
    def operator(name, callable = nil, &) = add(:operator, name, callable, &)

    # @return [Hash{Symbol => #call}] the registered step types, frozen
    def steps = @tables[:step].dup.freeze
    # @return [Hash{Symbol => #call}] the registered value sources, frozen
    def sources = @tables[:source].dup.freeze
    # @return [Hash{Symbol => #call}] the registered operators, frozen
    def operators = @tables[:operator].dup.freeze

    # Freezes the registry and what it holds, so a built pipeline can't change under it.
    # @return [self]
    def freeze
      @tables.each_value(&:freeze).freeze
      super
    end

    private

    def add(kind, name, callable, &block)
      built_in, count, signature = KINDS.fetch(kind)
      key = key!(kind, name)
      callable = one_callable(kind, key, callable, block)
      raise ConfigurationError, "#{kind} #{key.inspect} is built in" if built_in.include?(key)
      raise ConfigurationError, "#{kind} #{key.inspect} is already registered" if @tables[kind].key?(key)

      checked(kind, key, callable, count, signature)
      @tables[kind][key] = callable
      self
    end

    def key!(kind, name)
      raise ConfigurationError, "#{kind} #{Conditions::Reason.show(name)}: the registry is frozen" if frozen?

      return StepName.check!(name, ConfigurationError, "step name") if kind == :step

      Registered.name_of(name, "#{kind}s").to_sym
    end

    def one_callable(kind, key, callable, block)
      raise ConfigurationError, "#{kind} #{key.inspect}: takes a callable or a block, not both" if callable && block

      callable ||= block
      return callable if callable.respond_to?(:call)

      raise ConfigurationError, "#{kind} #{key.inspect}: needs a callable or a block, got " \
                                "#{Conditions::Reason.show(callable)}"
    end

    def checked(kind, key, callable, count, signature)
      Resolver.check_arity!(callable, count, signature)
    rescue ConfigurationError => e
      raise ConfigurationError, "#{kind} #{key.inspect}: #{e.message}"
    end
  end
end
