# frozen_string_literal: true

module PriceWaterfall
  class Loader
    # One problem with a config: where it is and what is wrong.
    #
    # @!attribute [r] path
    #   @return [String] where it is: +steps[3].if.all[0]+
    # @!attribute [r] message
    #   @return [String] what is wrong, without the path
    Problem = Data.define(:path, :message) do
      # @return [String] +path: message+
      def to_s = "#{path}: #{message}"
    end

    # @api private
    # Collects the problems found while reading a config, each with its path, so checking goes on
    # after the first. Errors from the steps name the field they are about (+condition.all[0]: ...+);
    # the path takes that field under the name data gives it (+steps[3].if.all[0]+).
    class Problems
      # Fields a step's own errors start with, and how data names them.
      FIELDS = { condition: "if", skip_if: "unless", value: "value", quantity: "quantity", cap: "cap" }.freeze
      # A step error about one field: +condition.all[0]: unknown key "equals"+.
      FIELD_ERROR = /\A(#{FIELDS.keys.join("|")})((?:\.\w+|\[\d+\])*): (.*)\z/m

      def initialize
        @list = []
        @steps = {}.compare_by_identity
      end

      # @return [Array<Problem>] in the order found
      def to_a = @list.dup

      # @return [Boolean]
      def empty? = @list.empty?

      # @raise [ConfigurationError] with the first problem, naming its step, if there is one
      def raise_first!
        first = @list.first
        raise ConfigurationError.new(first.to_s, step: @steps[first]) if first
      end

      # @return [Problem]
      def add(path, message, step: nil)
        Problem.new(path:, message:).tap do |problem|
          @list << problem
          @steps[problem] = step
        end
      end

      # Runs a check, recording what it raises at +at+ (or deeper, where the error says).
      # @return [Object, nil] what the block returns, or +nil+ when it raised
      def attempt(at)
        yield
      rescue ConfigurationError => e
        add(*located(e, at), step: e.step)
        nil
      end

      private

      # @return [Array(String, String)] the path and the message without it
      def located(error, at)
        found = /\A(#{Regexp.escape(at)}(?:\.\w+|\[\d+\])*): (.*)\z/m.match(error.message)
        at, message = found ? found.captures : [at, error.message]
        message = message.delete_prefix("step #{error.step.inspect}: ") if error.step
        field = FIELD_ERROR.match(message)
        field ? ["#{at}.#{FIELDS.fetch(field[1].to_sym)}#{field[2]}", field[3]] : [at, message]
      end
    end
  end
end
