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

      def condition_note(item, ctx)
        return skipped("condition", condition, item, ctx, held: false) if condition && !invoke(condition, item, ctx)

        skipped("skip_if", skip_if, item, ctx, held: true) if skip_if && invoke(skip_if, item, ctx)
      end

      # A data condition says why it skipped the step (+skipped (condition: item.qty 4 < 10)+). The
      # reason is worked out only now, on the skip path; if the condition gives a different result
      # this time (a registered source that changed), or is a callable that can't say why, the note
      # is {Step::SKIPPED} rather than a reason that doesn't match what happened.
      def skipped(label, condition, item, ctx, held:)
        return Step::SKIPPED unless condition.is_a?(Conditions::Compiled)

        again, why = invoke(Conditions::Explanation.new(condition), item, ctx)
        again == held ? "skipped (#{label}: #{why})".freeze : Step::SKIPPED
      end
    end
  end
end
