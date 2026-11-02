# frozen_string_literal: true

module PriceWaterfall
  # Callables registered in Ruby and named in data: value sources (+{ source: "contract_price" }+)
  # and condition operators (+op: "is_vip"+). They are passed in as a Hash of name => callable, so
  # data can only use functions the app chose to expose.
  module Registered
    module_function

    # Checks a Hash of registered callables as a whole: it must be a Hash, and no name may be
    # registered twice as a String and a Symbol (+"vip"+ and +:vip+).
    #
    # @param callables [Object] what was passed in
    # @param label [String] what it is, for error messages (+"sources"+, +"operators"+)
    # @return [Hash] a frozen copy
    # @raise [ConfigurationError] if it is not a Hash, or a name is registered twice
    def table(callables, label)
      unless callables.is_a?(Hash)
        raise ConfigurationError, "#{label}: must be a Hash of name => callable, got #{callables.inspect}"
      end

      callables.keys.group_by(&:to_s).each do |name, keys|
        raise ConfigurationError, "#{label}: #{name.inspect} is registered more than once" if keys.size > 1
      end
      callables.dup.freeze
    end

    # Finds a registered callable by name and checks it can be called with +signature+.
    #
    # @param name [Object] the name given in data
    # @param callables [Hash{Symbol, String => #call}] the registered callables
    # @param kind [String] what is looked up, for error messages (+"source"+, +"operator"+)
    # @param key [String] the data key holding the name, for error messages (+"source"+, +"op"+)
    # @param signature [Array(Integer, String)] number of arguments and their description
    # @param at [String] where the name is, for error messages
    # @return [Array(Symbol, #call)] the registered name and its callable
    # @raise [ConfigurationError] if +name+ is not a String or Symbol, is unknown or registered
    #   twice, or its callable can't take +signature+
    # @example
    #   Registered.find("vip", { vip: ->(value, _arg) { value } }, kind: "operator", key: "op",
    #                   signature: [2, "(value, arg)"], at: "condition")  # => [:vip, #<Proc>]
    def find(name, callables, kind:, key:, signature:, at:)
      unless name.is_a?(String) || name.is_a?(Symbol)
        raise ConfigurationError, "#{at}: #{key} must be a name, got #{name.inspect}"
      end

      registered, callable = lookup(name, table(callables, "#{at}: #{kind}s"), kind, at)
      label = "#{at}: #{kind} #{registered.to_s.inspect}"
      raise ConfigurationError, "#{label} is not callable, got #{callable.inspect}" unless callable.respond_to?(:call)

      check_arity(callable, signature, label)
      [registered.to_sym, callable]
    end

    # @api private
    def lookup(name, callables, kind, at)
      callables.find { |registered, _| registered.to_s == name.to_s } ||
        raise(ConfigurationError, "#{at}: unknown #{kind} #{name.to_s.inspect}" \
                                  "#{" (registered: #{callables.keys.join(", ")})" unless callables.empty?}")
    end

    # @api private
    def check_arity(callable, (count, description), label)
      Resolver.check_arity!(callable, count, description)
    rescue ConfigurationError => e
      raise ConfigurationError, "#{label}: #{e.message}"
    end
    private_class_method :lookup, :check_arity
  end
end
