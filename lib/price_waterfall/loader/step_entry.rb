# frozen_string_literal: true

module PriceWaterfall
  class Loader
    # @api private
    # Reads one step entry (+{ "type": "percent", "name": "promo", "value": 10 }+) and builds it
    # with the {Builder} method of the same name, so the DSL and data share every check.
    class StepEntry
      # Keys every step type except +base+ takes, besides its own.
      COMMON = %i[type name if unless starts_at ends_at].freeze
      # The keys each built-in step type takes.
      KEYS = {
        base: %i[type name value], override: COMMON + %i[value], percent: COMMON + %i[value],
        surcharge: COMMON + %i[value], amount: COMMON + %i[value cap], tiered: COMMON + %i[tiers quantity],
        rounding: COMMON + %i[mode to]
      }.freeze
      # The keys each built-in step type needs.
      REQUIRED = {
        base: %i[value], override: %i[name value], percent: %i[name value], surcharge: %i[name value],
        amount: %i[name value], tiered: %i[name tiers quantity]
      }.freeze

      # @param builder [Builder] collects the built steps, with the shared sources, operators and clock
      # @param registry [Registry] the custom step types the config may name
      def initialize(builder, registry)
        @builder = builder
        @registry = registry
      end

      # @param entry [Object] one entry of +steps+
      # @param at [String] its path, +steps[3]+
      # @return [Symbol] its built-in or registered type
      # @raise [ConfigurationError] if it is not a Hash, or its type is missing or unknown
      def type!(entry, at)
        unless entry.is_a?(Hash)
          raise ConfigurationError, "#{at}: must be a Hash, got #{Conditions::Reason.show(entry)}"
        end

        type = entry.find { |key, _| key.to_s == "type" }&.last
        raise ConfigurationError, "#{at}: missing type" if type.nil?

        known(Registered.name_of(type, "#{at}.type").to_sym, at)
      end

      # @param type [Symbol] from {#type!}
      # @return [Hash{Symbol => Object}] the entry's fields
      # @raise [ConfigurationError] if a key is unknown or given twice, or a required one is missing
      def fields!(entry, type, at)
        fields = Keys.read(entry, allowed(type, entry), at)
        missing = REQUIRED.fetch(type, []) - fields.keys
        raise ConfigurationError, "#{at}: missing #{missing.join(", ")}" unless missing.empty?

        fields
      end

      # @return [Steps::Step] the step, added to the builder
      # @raise [ConfigurationError] if the step can't be built from the fields
      def build(type, fields)
        options = fields.slice(:if, :unless, :starts_at, :ends_at)
        case type
        when :base then @builder.base(base_name(fields), fields[:value])
        when :tiered then @builder.tiered(fields[:name], fields[:tiers], quantity: fields[:quantity], **options)
        when :rounding then rounding(fields, options)
        when *Builder::VALUE_STEPS.keys
          @builder.public_send(type, fields[:name], fields[:value], **options, **fields.slice(:cap))
        else custom(type, fields, options)
        end
      end

      private

      def known(type, at)
        return type if KEYS.key?(type) || @registry.steps.key?(type)

        raise ConfigurationError, "#{at}.type: unknown step type #{type.to_s.inspect} (expected one of: " \
                                  "#{(KEYS.keys + @registry.steps.keys).join(", ")})"
      end

      # A registered step type takes any other keys, as its params.
      def allowed(type, entry)
        KEYS.fetch(type) do
          COMMON | entry.keys.grep(String).select(&:valid_encoding?).map(&:to_sym) | entry.keys.grep(Symbol)
        end
      end

      # The name is checked and passed first, so a Symbol value (as YAML can give) is never read as it.
      def base_name(fields) = StepName.check!(fields.fetch(:name, :base), ConfigurationError, "name")

      def rounding(fields, options)
        modes = fields.key?(:mode) ? [fields[:mode]] : []
        @builder.rounding(*modes, name: fields.fetch(:name, :rounding), **options, **fields.slice(:to))
      end

      def custom(type, fields, options)
        callable = @registry.steps.fetch(type)
        params = frozen_copy(fields.except(*COMMON))
        @builder.step(fields.fetch(:name, type), **options) do |cents, item, ctx|
          callable.call(cents, item, ctx, params)
        end
      end

      # @return [Object] +value+ with every Hash, Array and String in it copied and frozen, so a
      #   custom step's params can't change after loading
      def frozen_copy(value)
        case value
        when Hash then value.to_h { |key, entry| [key, frozen_copy(entry)] }.freeze
        when Array then value.map { |entry| frozen_copy(entry) }.freeze
        when String then value.dup.freeze
        else value
        end
      end
    end
  end
end
