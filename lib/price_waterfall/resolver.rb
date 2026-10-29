# frozen_string_literal: true

module PriceWaterfall
  # Turns any step input into an object that responds to +call(item, ctx)+, so steps never care
  # whether they were given a Ruby callable or a plain value.
  module Resolver
    module_function

    # @param input [#call, Object] a callable taking +(item, ctx)+, or a literal value
    # @return [#call] +input+ itself if it responds to +call+, otherwise a {Values::Literal}
    # @example
    #   Resolver.build(->(item, _ctx) { item[:qty] })  # => the lambda
    #   Resolver.build(10).call(item, ctx)             # => 10
    def build(input) = input.respond_to?(:call) ? input : Values::Literal.new(input)
  end
end
