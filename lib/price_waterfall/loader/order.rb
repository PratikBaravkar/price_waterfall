# frozen_string_literal: true

module PriceWaterfall
  class Loader
    # @api private
    # The pipeline's rules about its steps, checked with the path of each step at fault: the first
    # step is a base and only it; names are unique; the step named +:rounding+ is a rounding step
    # and last ({Pipeline.check!} raises only the first). Types come from the config, so a step that
    # failed to build doesn't cause more problems.
    module Order
      module_function

      # @param types [Array<Symbol, nil>] each entry's type, +nil+ where it couldn't be read
      # @param built [Hash{Integer => Steps::Step}] the steps that were built, by position
      # @param problems [Problems]
      # @return [void]
      def check(types, built, problems)
        problems.add("steps[0]", "the first step must be a base") unless [:base, nil].include?(types.first)
        types.each_with_index.drop(1).each do |type, index|
          problems.add("steps[#{index}]", "only the first step can be a base") if type == :base
        end
        names(built, problems)
        rounding(built, types.size, problems)
      end

      # @api private
      def names(built, problems)
        seen = {}
        built.each do |index, step|
          first = seen[step.name]
          problems.add("steps[#{index}]", "step name #{step.name.inspect} is already used by steps[#{first}]") if first
          seen[step.name] ||= index
        end
      end

      # @api private
      def rounding(built, count, problems)
        index, step = built.find { |_, found| found.name == :rounding }
        return unless step

        if !step.is_a?(Steps::Round)
          problems.add("steps[#{index}]",
                       "the name :rounding is kept for the rounding step; give this step another name")
        elsif index != count - 1
          problems.add("steps[#{index}]", "the rounding step must be last; give an earlier rounding its own name")
        end
      end
      private_class_method :names, :rounding
    end
  end
end
