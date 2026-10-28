# frozen_string_literal: true

module PriceWaterfall
  # Raised at call time when a step produces or receives an amount that is not allowed,
  # e.g. a Float instead of Integer cents, a negative price or a percentage outside 0..100.
  class InvalidAmount < Error; end
end
