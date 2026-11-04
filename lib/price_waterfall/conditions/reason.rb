# frozen_string_literal: true

module PriceWaterfall
  module Conditions
    # Writes why a data condition held or not, for trace notes:
    # +skipped (condition: item.qty 4 < 10)+. Every reason is written as a fact that is true, so
    # +all+, +any+ and +not+ can pass reasons on without rewording them.
    #
    # Values are shortened so a long list can't swamp the note. Lists and Hashes are written by the
    # gem rather than by +inspect+, so a note reads the same on every Ruby version, and a Hash shows
    # only its size, keeping customer data out of it.
    module Reason
      # Longest value written, in characters, before it is cut short with "...".
      MAX_LENGTH = 40
      # How many entries of a long list, or reasons of a group, are written before the rest are counted.
      MAX_ENTRIES = 3
      # How a comparison that held is written, by operator.
      HELD = { eq: "==", not_eq: "!=", in: "in", not_in: "not in", gt: ">", gte: ">=", lt: "<", lte: "<=",
               between: "between", present: "is present", blank: "is blank" }.freeze
      # Written for a value that can't be shown safely.
      UNPRINTABLE = "#<unprintable>"
      # How a comparison that failed is written: the opposite test, so the note reads as a fact.
      FAILED = { eq: "!=", not_eq: "==", in: "not in", not_in: "in", gt: "<=", gte: "<", lt: ">=", lte: ">",
                 between: "not between", present: "is not present", blank: "is not blank" }.freeze

      module_function

      # @param resolver [#call] what was read
      # @param found [Object] the value read
      # @param operator [Symbol] one of {Comparison::OPERATORS}
      # @param compared [Array(#call, Object)] the operand's resolver and its value
      # @param held [Boolean] whether the comparison held
      # @param comparable [Boolean] whether the two could be compared at all
      # @return [String] e.g. +item.qty 4 < 10+, +item.qty "12" can't be compared with 10+,
      #   +item.qty is missing+, +ctx.min_qty is missing+
      def comparison(resolver, found, operator, compared, held:, comparable:)
        operand_resolver, operand = compared
        return missing(resolver) if missing?(resolver, found)
        return missing(operand_resolver) if missing?(operand_resolver, operand) && !comparable

        subject = subject(resolver, found)
        return "#{subject} can't be compared with #{show(operand)}" unless comparable

        words = (held ? HELD : FAILED).fetch(operator)
        %i[present blank].include?(operator) ? "#{subject} #{words}" : "#{subject} #{words} #{show(operand)}"
      end

      # @api private
      # +nil.equal?+ works for any value, even a BasicObject without +nil?+.
      def missing?(resolver, value) = nil.equal?(value) && !resolver.is_a?(Values::Literal)

      # @api private
      def missing(resolver) = "#{label(resolver)} is missing"

      # @param reasons [Array<String>] facts that all hold
      # @return [String] the first few joined with "and", the rest counted
      # @example
      #   Reason.join(%w[a b c d e])  # => "a and b and c and 2 more"
      def join(reasons)
        shown = reasons.first(MAX_ENTRIES)
        shown << "#{reasons.size - MAX_ENTRIES} more" if reasons.size > MAX_ENTRIES
        shown.join(" and ")
      end

      # @param resolver [#call] what a condition read
      # @param found [Object] the value it gave
      # @return [String] its label and value (+item.qty 4+), or just the value for a literal
      def subject(resolver, found) = resolver.is_a?(Values::Literal) ? show(found) : "#{label(resolver)} #{show(found)}"

      # @param resolver [#call] what a condition reads (a {Values::Path}, {Values::Source} ...)
      # @return [String] how a trace names it: +item.qty+, +ctx.price_list[item.sku]+, +source contract_price+
      def label(resolver) = resolver.respond_to?(:label) ? resolver.label : "value"

      # @param value [Object]
      # @return [String] +value+ written briefly
      # @example
      #   Reason.show(%w[A B C D E])  # => '["A", "B", "C", ... 2 more]'
      #   Reason.show({ vip: true })   # => "{1 key}"
      def show(value) = brief(value, nested: false)

      # @api private
      # A list is not cut as a whole: each entry is, so the count of the rest is always shown. A
      # list inside a list is written as "[...]", so a list that contains itself can't recurse.
      # Anything that can't be written safely becomes {UNPRINTABLE}, without calling a method on it.
      def brief(value, nested:)
        return nested ? "[...]" : list(value) if value.is_a?(Array) || value.is_a?(Set)
        return "{#{value.size} key#{"s" unless value.size == 1}}" if value.is_a?(Hash)

        inspected(value)
      rescue StandardError
        UNPRINTABLE
      end

      # @api private
      # A long String is cut before +inspect+, so a huge one isn't written out in full first.
      def inspected(value)
        text = value.is_a?(String) ? value[0, MAX_LENGTH].inspect : value.inspect
        text.length > MAX_LENGTH ? "#{text[0, MAX_LENGTH - 3]}..." : text
      end

      # @api private
      def list(value)
        shown = value.first(MAX_ENTRIES).map { |entry| brief(entry, nested: true) }
        shown << "... #{value.size - MAX_ENTRIES} more" if value.size > MAX_ENTRIES
        "[#{shown.join(", ")}]"
      end
      private_class_method :missing?, :missing, :brief, :inspected, :list
    end
  end
end
