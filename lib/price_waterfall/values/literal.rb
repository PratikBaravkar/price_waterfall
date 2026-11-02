# frozen_string_literal: true

module PriceWaterfall
  # Value sources: objects that produce a step input from the item and context.
  module Values
    # A fixed value written straight into the pipeline (+percent :promo, 10+ or +"value": 10+).
    class Literal
      include Builtin

      # @return [Object] the value returned on every call
      attr_reader :value

      # @param value [Object]
      def initialize(value)
        @value = value
        freeze
      end

      # @param _item [Object] ignored
      # @param _ctx [Object] ignored
      # @return [Object] {#value}
      def call(_item, _ctx) = value

      # @return [String] how a trace shows this value, shortened
      def label = Conditions::Reason.show(value)
    end
  end
end
