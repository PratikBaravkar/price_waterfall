# frozen_string_literal: true

# A source, operator or clock that returns the same value every time and counts its calls, for
# checking that user code runs once per pricing.
class CallCounter
  # @return [Integer] how many times it has been called
  attr_reader :calls

  # @param value [Object] what every call returns
  def initialize(value)
    @value = value
    @calls = 0
  end

  # @return [Object] the value given to {#initialize}
  def call(*)
    @calls += 1
    @value
  end
end
