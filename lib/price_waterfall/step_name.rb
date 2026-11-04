# frozen_string_literal: true

module PriceWaterfall
  # The rule for step names, shared by {Steps::Step} and {Entry}: a non-blank Symbol or String in a
  # valid, ASCII-compatible encoding (such as UTF-8) with no control characters, since a line break
  # would break {Result#explain}'s one-line-per-step layout.
  module StepName
    module_function

    # @param name [Object]
    # @param error [Class] the error to raise
    # @param label [String] what the name is, for the message (+"step name"+, +"entry step"+)
    # @return [Symbol] +name+ as a Symbol
    # @raise [Error] of class +error+ when +name+ breaks the rule
    # @example
    #   StepName.check!("a\nb", ConfigurationError, "step name")
    #   # ConfigurationError: step name must not contain control characters such as line breaks, got "a\nb"
    def check!(name, error, label)
      problem = problem(name)
      return name.to_sym unless problem

      raise error, "#{label} #{problem}, got #{Conditions::Reason.show(name)}"
    end

    # @param name [Object]
    # @return [String, nil] what is wrong with +name+, or +nil+ when it is fine
    def problem(name)
      text = name.to_s if name.is_a?(Symbol) || name.is_a?(String)
      return "must be a non-blank Symbol or String" if text.nil?
      return "must have a valid, ASCII-compatible encoding such as UTF-8" unless readable?(text)
      return "must be a non-blank Symbol or String" if text.match?(/\A[[:space:]]*\z/)

      "must not contain control characters such as line breaks" if text.match?(/[[:cntrl:]]/)
    end

    # @api private
    def readable?(text) = text.valid_encoding? && text.encoding.ascii_compatible?
    private_class_method :readable?
  end
end
