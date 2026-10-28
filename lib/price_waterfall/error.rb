# frozen_string_literal: true

module PriceWaterfall
  # Base class for every error raised by the gem, so callers can rescue them all at once.
  #
  # @example
  #   begin
  #     pricing.call(item, ctx)
  #   rescue PriceWaterfall::Error => e
  #     logger.warn(e.message)
  #   end
  class Error < StandardError; end
end
