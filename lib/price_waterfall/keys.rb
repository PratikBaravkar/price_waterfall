# frozen_string_literal: true

module PriceWaterfall
  # Reads the keys of a data description ({ "item" => "qty" } or { item: "qty" }), so configs work
  # with String or Symbol keys alike and typos are caught instead of ignored.
  module Keys
    module_function

    # @param hash [Hash] the description, with String or Symbol keys
    # @param allowed [Array<Symbol>] the keys it may have
    # @param at [String] where the description is, for error messages (e.g. "condition.all[0]")
    # @return [Hash{Symbol => Object}] the same entries with Symbol keys
    # @raise [ConfigurationError] on an unknown key, a key given twice ("item" and :item), or a key
    #   that is not a String or Symbol
    # @example
    #   Keys.read({ "ctx" => "tier" }, %i[item ctx], "value")  # => { ctx: "tier" }
    def read(hash, allowed, at)
      hash.each_with_object({}) do |(key, value), read|
        name = name_for(key, allowed, at)
        raise ConfigurationError, "#{at}: key #{name.name.inspect} is given twice" if read.key?(name)

        read[name] = value
      end
    end

    # @api private
    def name_for(key, allowed, at)
      unless key.is_a?(Symbol) || key.is_a?(String)
        raise ConfigurationError, "#{at}: keys must be Strings or Symbols, got #{Conditions::Reason.show(key)}"
      end

      allowed.find { |name| name.name == key.to_s } ||
        raise(ConfigurationError, "#{at}: unknown key #{Conditions::Reason.show(key.to_s)} " \
                                  "(expected one of: #{allowed.join(", ")})")
    end
    private_class_method :name_for
  end
end
