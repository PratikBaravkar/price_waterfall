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
      #   +ctx.min_qty is missing+, +item.coupon and ctx.used are missing+
      def comparison(resolver, found, operator, compared, held:, comparable:)
        operand_resolver, operand = compared
        gaps = gaps([resolver, found], compared)
        return missing(gaps + missing_entries(operand_resolver, operand)) unless gaps.empty?

        subject = subject(resolver, found)
        unless comparable
          entries = missing_entries(operand_resolver, operand)
          return entries.empty? ? not_comparable(subject, operator, operand) : missing(entries)
        end

        words = (held ? HELD : FAILED).fetch(operator)
        %i[present blank].include?(operator) ? "#{subject} #{words}" : "#{subject} #{words} #{show(operand)}"
      end

      # @param resolver [#call] what was read
      # @param found [Object] the value read
      # @param name [Symbol] the registered operator
      # @param given [Array(#call, Object)] the argument's resolver and its value (+nil+ when none)
      # @param held [Boolean] whether the operator returned a truthy value
      # @return [String] e.g. +ctx.spend 150 is over 100+, +ctx.customer is missing+,
      #   +ctx.limit is missing+
      def operator(resolver, found, name, given, held:)
        gaps = gaps([resolver, found], given)
        return missing(gaps) unless gaps.empty?

        arg = given.last

        "#{subject(resolver, found)} #{held ? "is" : "is not"} #{name}#{" #{show(arg)}" unless arg.nil?}"
      end

      # @api private
      # +nil.equal?+ works for any value, even a BasicObject without +nil?+.
      def missing?(resolver, value) = nil.equal?(value) && !resolver.is_a?(Values::Literal)

      # @api private
      # @return [Array<#call>] the resolvers, of +[resolver, value]+ pairs, whose value is missing
      def gaps(*pairs) = pairs.select { |resolver, value| missing?(resolver, value) }.map(&:first)

      # @api private
      # @param resolvers [Array<#call>] one or more resolvers whose values are missing
      def missing(resolvers)
        "#{resolvers.map { |resolver| label(resolver) }.join(" and ")} #{resolvers.one? ? "is" : "are"} missing"
      end

      # @api private
      # @return [Array<#call>] the missing entries of a list operand (+between: [{ ctx: "lo" }, 10]+),
      #   named so the item isn't blamed for them
      def missing_entries(resolver, operand)
        resolver.is_a?(Values::List) && operand.is_a?(Array) ? gaps(*resolver.entries.zip(operand)) : []
      end

      # @api private
      def not_comparable(subject, operator, operand)
        return "#{subject} can't be checked" if %i[present blank].include?(operator)

        "#{subject} can't be compared with #{show(operand)}"
      end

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
      # Only simple values are written out. Any other object is written as its class (+#<User>+),
      # which is cheaper than +inspect+ and keeps a model's attributes, such as an email, out of the
      # note, as a Hash's size does. A list is cut entry by entry, so the count of the rest always
      # shows; a list inside a list is written as "[...]", so a list that contains itself can't
      # recurse. Anything that can't be written safely becomes {UNPRINTABLE}. The +when+ tests call
      # the classes, not the value; only +is_a?+ is asked of other objects, so a time that stands in
      # for Time (+ActiveSupport::TimeWithZone+) is written as a time.
      def brief(value, nested:)
        case value
        when Array, Set, Hash then collection(value, nested)
        when String then string(value)
        when Numeric then cut(number(value))
        when Time then time(value)
        when Symbol, true, false, nil then cut(value.inspect)
        else object(value)
        end
      rescue StandardError
        UNPRINTABLE
      end

      # @api private
      # @return [String] an Integer, Rational or BigDecimal (as conditions parse numbers to) written
      #   as a decimal with {Number.format}, the way step notes write numbers: +12.5+, not +(25/2)+
      #   or +0.125e2+. A huge number is written approximately, signed inside the tilde: +~-1e300000+.
      def number(value)
        return value.inspect unless value.is_a?(Integer) || value.is_a?(Rational) || big_decimal?(value)

        text = huge_decimal?(value) ? approximate_decimal(value.abs) : Number.format(value.abs.to_r)
        return text unless value.negative?

        text.start_with?("~") ? "~-#{text[1..]}" : "-#{text}"
      end

      # @api private
      # A BigDecimal with more digits than {Number.format} writes out isn't converted to a huge
      # Rational first.
      def huge_decimal?(value)
        big_decimal?(value) && [value.exponent.abs, value.precision].max > Number::MAX_DIGITS
      end

      # @api private
      # @return [String] a positive BigDecimal written approximately, like {Number.format} writes a
      #   huge Rational: +~1.0e+50+, or +~1e1000000+ beyond what a Float can hold
      def approximate_decimal(value)
        float = value.to_f
        float.finite? && !float.zero? ? "~#{float}" : "~1e#{value.exponent - 1}"
      end

      # @api private
      def big_decimal?(value) = defined?(BigDecimal) && value.is_a?(BigDecimal) && value.finite?

      # @api private
      # @return [String] ISO-8601, as time window notes write times, with milliseconds when the
      #   time has a fraction of a second
      def time(value) = value.iso8601(value.subsec.zero? ? 0 : 3)

      # @api private
      # @return [String] a time (see {.time}), or the class of any other object (+#<User>+); a
      #   BasicObject, which has no +is_a?+, is written by its class too
      def object(value)
        klass = Kernel.instance_method(:class).bind_call(value)
        return time(value) if klass.method_defined?(:is_a?) && value.is_a?(Time)

        "#<#{klass.name || "anonymous"}>"
      end

      # @api private
      def collection(value, nested)
        return "{#{value.size} key#{"s" unless value.size == 1}}" if value.is_a?(Hash)

        nested ? "[...]" : list(value)
      end

      # @api private
      # A long String is cut before +inspect+, so a huge one isn't written out first, and keeps
      # its closing quote even when +inspect+ adds escapes for quotes or backslashes. The cut part
      # is converted to UTF-8 (see {Result.utf8}), so a String in any encoding can be cut.
      def string(value)
        text = value.inspect if value.length <= MAX_LENGTH
        return text if text && text.length <= MAX_LENGTH

        head = Result.utf8(value[0, MAX_LENGTH])
        length = [head.length, MAX_LENGTH - 5].min
        length -= 1 while length.positive? && "#{head[0, length]}...".inspect.length > MAX_LENGTH
        "#{head[0, length]}...".inspect
      end

      # @api private
      def cut(text) = text.length > MAX_LENGTH ? "#{text[0, MAX_LENGTH - 3]}..." : text

      # @api private
      def list(value)
        shown = value.first(MAX_ENTRIES).map { |entry| brief(entry, nested: true) }
        shown << "... #{value.size - MAX_ENTRIES} more" if value.size > MAX_ENTRIES
        "[#{shown.join(", ")}]"
      end
      private_class_method :missing?, :gaps, :missing, :missing_entries, :not_comparable, :brief, :number,
                           :huge_decimal?, :approximate_decimal, :big_decimal?, :time, :object, :collection,
                           :string, :cut, :list
    end
  end
end
