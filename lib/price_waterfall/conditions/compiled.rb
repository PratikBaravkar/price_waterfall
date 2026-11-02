# frozen_string_literal: true

module PriceWaterfall
  module Conditions
    # @api private
    # Marks the conditions {Compiler} builds, so a step accepts one as +condition:+ while still
    # rejecting the gem's value resolvers there (+Values::List.new([])+ would always be truthy).
    module Compiled
      include Builtin
    end
  end
end
