# frozen_string_literal: true

module PriceWaterfall
  module Values
    # A list whose entries are each a literal or a value description, e.g. the operand of +in:+
    # or +between:+ in a condition.
    class List
      include Builtin

      # @return [Array<#call>] one resolver per entry
      attr_reader :entries

      # @param entries [Array<#call>]
      def initialize(entries)
        @entries = entries.dup.freeze
        freeze
      end

      # @param item [Object]
      # @param ctx [Object]
      # @return [Array] each entry resolved
      def call(item, ctx) = entries.map { |entry| entry.call(item, ctx) }

      # @return [String] how a trace names the list: its entries' labels, +[ctx.lo, 10]+
      def label = "[#{entries.map { |entry| Conditions::Reason.label(entry) }.join(", ")}]"
    end
  end
end
