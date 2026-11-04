# frozen_string_literal: true

module PriceWaterfall
  # The rule for step names, shared by {Steps::Step} and {Entry}: a non-blank Symbol or String with
  # a valid encoding and no control characters, since a line break would break
  # {Result#explain}'s one-line-per-step layout.
  module StepName
    module_function

    # @param name [Object]
    # @return [String, nil] what is wrong with +name+, or +nil+ when it is fine
    # @example
    #   StepName.problem("a\nb")  # => "must not contain control characters such as line breaks"
    def problem(name)
      text = name.to_s if name.is_a?(Symbol) || name.is_a?(String)
      return "must be a non-blank Symbol or String" if text.nil?
      return "must have a valid encoding" unless text.valid_encoding?
      return "must be a non-blank Symbol or String" if text.strip.empty?

      "must not contain control characters such as line breaks" if text.match?(/[[:cntrl:]]/)
    end
  end
end
