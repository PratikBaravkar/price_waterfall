# frozen_string_literal: true

module PriceWaterfall
  module Conditions
    # A test registered in Ruby and named in data: +{ ctx: "customer", op: "is_vip" }+, optionally
    # with +arg:+. Operators are passed in as a Hash of name => callable +(value, arg)+.
    class Custom
      include Compiled

      # @return [#call] resolver for the value being tested
      attr_reader :value
      # @return [Symbol] the operator's name
      attr_reader :name
      # @return [#call] resolver for the argument (+nil+ when none is given)
      attr_reader :arg

      # @param value [#call] resolver for the value being tested
      # @param name [String, Symbol] name of a registered operator
      # @param arg [#call] resolver for the argument
      # @param operators [Hash{Symbol, String => #call}] the registered operators
      # @param at [String] where the condition is, for error messages
      # @raise [ConfigurationError] if +name+ is not registered, or its callable can't take +(value, arg)+
      def initialize(value, name, arg, operators, at:)
        @name, @operator = Registered.find(name, operators, kind: "operator", key: "op",
                                                            signature: [2, "(value, arg)"], at:)
        @value = value
        @arg = arg
        freeze
      end

      # @param item [Object]
      # @param ctx [Object]
      # @return [Array(Boolean, #call)] whether the registered operator returned a truthy value, and
      #   a callable returning why, e.g. +ctx.customer {...} is not is_vip+
      def check(item, ctx)
        found = value.call(item, ctx)
        given = arg.call(item, ctx)
        held = UserCode.call(@operator, found, given) ? true : false
        [held, lambda {
          "#{Reason.subject(value, found)} #{held ? "is" : "is not"} #{name}" \
            "#{" #{Reason.show(given)}" unless given.nil?}"
        }]
      end
    end
  end
end
