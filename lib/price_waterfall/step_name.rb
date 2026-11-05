# frozen_string_literal: true

module PriceWaterfall
  # The rule for step names, shared by {Steps::Step} and {Entry} so a step and the entries it makes
  # always have the same name: a non-blank Symbol or String that converts to UTF-8 (binary text is
  # read as UTF-8 bytes), with no control characters, since a line break would break
  # {Result#explain}'s one-line-per-step layout. The name is checked after it is converted, so a
  # control character can't get in as bytes.
  module StepName
    # Said of a name that is not a Symbol or String, or is blank.
    BLANK = "must be a non-blank Symbol or String"

    module_function

    # @param name [Object]
    # @param error [Class] the error to raise
    # @param label [String] what the name is, for the message (+"step name"+, +"entry step"+)
    # @return [Symbol] +name+ as a UTF-8 Symbol
    # @raise [Error] of class +error+ when +name+ breaks the rule
    # @example
    #   StepName.check!("rabais_\xC3\xA9t\xC3\xA9".b, ConfigurationError, "step name")  # => :rabais_été
    #   StepName.check!("a\nb", ConfigurationError, "step name")
    #   # ConfigurationError: step name must not contain control characters such as line breaks, got "a\nb"
    def check!(name, error, label)
      text = utf8(name)
      problem = problem(name, text)
      return text.to_sym unless problem

      raise error, "#{label} #{problem}, got #{Conditions::Reason.show(name)}"
    end

    # @param name [Object]
    # @param text [String, nil] +name+ in UTF-8, as {.utf8} gives it
    # @return [String, nil] what is wrong with +name+, or +nil+ when it is fine
    def problem(name, text = utf8(name))
      return BLANK unless name.is_a?(Symbol) || name.is_a?(String)
      return "must be text that converts to UTF-8" if text.nil?
      return BLANK if text.match?(/\A[[:space:]]*\z/)

      "must not contain control characters such as line breaks" if text.match?(/[[:cntrl:]]/)
    end

    # @param name [Object]
    # @return [String, nil] +name+ in UTF-8, or +nil+ when it is not a Symbol or String, or its
    #   bytes are invalid or can't be converted. Nothing is replaced: a name must stay the same.
    def utf8(name)
      return unless name.is_a?(Symbol) || name.is_a?(String)

      text = name.to_s
      text = text.b.force_encoding(Encoding::UTF_8) if text.encoding == Encoding::BINARY
      text.encode(Encoding::UTF_8) if text.valid_encoding?
    rescue EncodingError
      nil
    end
  end
end
