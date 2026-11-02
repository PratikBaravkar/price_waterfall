# frozen_string_literal: true

module PriceWaterfall
  module Steps
    # @api private
    # Decides whether a {Step} is skipped and writes the note saying why: outside its time window,
    # or by its +condition:+ / +skip_if:+. Expects +window+, +condition+, +skip_if+ and +invoke+.
    module Skipping
      private

      # @return [String, nil] why the step is skipped, or +nil+ when it runs
      def skip_note(item, ctx)
        window_note(ctx) || condition_note(item, ctx)
      end

      def window_note(ctx)
        window&.skip_note(window.now_from(ctx) || invoke(window.clock))
      end

      # A data condition says why it skipped the step (+skipped (condition: item.qty 4 < 10)+); a
      # callable can't, so its note is {Step::SKIPPED}.
      def condition_note(item, ctx)
        held, why = test(condition, item, ctx) if condition
        return skipped("condition", why) if condition && !held

        hit, why = test(skip_if, item, ctx) if skip_if
        skipped("skip_if", why) if skip_if && hit
      end

      def test(condition, item, ctx)
        return invoke(condition, item, ctx, via: :check) if condition.is_a?(Conditions::Compiled)

        [invoke(condition, item, ctx), nil]
      end

      def skipped(label, why) = why ? "skipped (#{label}: #{why.call})".freeze : Step::SKIPPED
    end
  end
end
