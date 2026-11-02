# frozen_string_literal: true

module PriceWaterfall
  module Conditions
    # Writes why a data condition held or not, for trace notes:
    # +skipped (condition: item.qty 4 < 10)+. Values are shortened so a long list can't swamp the
    # note. Lists and Hashes are written by the gem rather than by +inspect+, so a note reads the
    # same on every Ruby version, and a Hash shows only its size, keeping customer data out of it.
    module Reason
      # Longest value written, in characters, before it is cut short with "...".
      MAX_LENGTH = 40
      # How many entries of a long list are written before the rest are counted.
      MAX_ENTRIES = 3
      # How a comparison that held is written, by operator.
      HELD = { eq: "==", not_eq: "!=", in: "in", not_in: "not in", gt: ">", gte: ">=", lt: "<", lte: "<=",
               between: "between", present: "is present", blank: "is blank" }.freeze
      # How a comparison that failed is written: the opposite test, so the note reads as a fact.
      FAILED = { eq: "!=", not_eq: "==", in: "not in", not_in: "in", gt: "<=", gte: "<", lt: ">=", lte: ">",
                 between: "not between", present: "is not present", blank: "is not blank" }.freeze

      module_function

      # @param subject [String] what was read and its value, from {subject}
      # @param operator [Symbol] one of {Comparison::OPERATORS}
      # @param operand [Object] what it was compared with
      # @param held [Boolean] whether the comparison held
      # @param comparable [Boolean] whether the two could be compared at all
      # @return [String] e.g. +item.qty 4 < 10+, +item.qty "12" can't be compared with 10+
      def comparison(subject, operator, operand, held:, comparable:)
        return "#{subject} can't be compared with #{show(operand)}" unless comparable

        words = (held ? HELD : FAILED).fetch(operator)
        %i[present blank].include?(operator) ? "#{subject} #{words}" : "#{subject} #{words} #{show(operand)}"
      end

      # @param value [Object]
      # @return [String] +value+ written briefly
      # @example
      #   Reason.show(%w[A B C D E])  # => '["A", "B", "C", ... 2 more]'
      #   Reason.show({ vip: true })   # => "{1 key}"
      def show(value)
        text = if value.is_a?(Array) || value.is_a?(Set) then list(value)
               elsif value.is_a?(Hash) then "{#{value.size} key#{"s" unless value.size == 1}}"
               else value.inspect
               end
        text.length > MAX_LENGTH ? "#{text[0, MAX_LENGTH - 3]}..." : text
      rescue StandardError
        "#<#{value.class}>"
      end

      # @param resolver [#call] what a condition read
      # @param found [Object] the value it gave
      # @return [String] its label and value (+item.qty 4+), or just the value for a literal
      def subject(resolver, found) = resolver.is_a?(Values::Literal) ? show(found) : "#{label(resolver)} #{show(found)}"

      # @param resolver [#call] what a condition reads (a {Values::Path}, {Values::Source} ...)
      # @return [String] how a trace names it: +item.qty+, +ctx.price_list[item.sku]+, +source contract_price+
      def label(resolver) = resolver.respond_to?(:label) ? resolver.label : "value"

      # @api private
      def list(value)
        shown = value.first(MAX_ENTRIES).map { |entry| show(entry) }
        shown << "... #{value.size - MAX_ENTRIES} more" if value.size > MAX_ENTRIES
        "[#{shown.join(", ")}]"
      end
      private_class_method :list
    end
  end
end
