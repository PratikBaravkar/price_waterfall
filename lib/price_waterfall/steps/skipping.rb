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
        window_note || condition_note(item, ctx)
      end

      # "Now" comes from the run (see {Run#time}), so every step in it sees the same moment.
      def window_note
        window&.skip_note(Run.current.time(window.clock) { invoke(window.clock) })
      end

      def condition_note(item, ctx)
        return skipped("condition", condition, item, ctx, held: false) if condition && !invoke(condition, item, ctx)

        skipped("skip_if", skip_if, item, ctx, held: true) if skip_if && invoke(skip_if, item, ctx)
      end

      # A data condition says why it skipped the step (+skipped (condition: item.qty 4 < 10)+). The
      # reason is worked out only now, on the skip path. The note is just the label instead
      # ({Step::SKIPPED}, +skipped (skip_if)+) when the condition is a callable that can't say why,
      # gives a different result this time (a registered source that changed), or fails while the
      # note is written: the step was already skipped, and writing its note must never stop pricing.
      def skipped(label, condition, item, ctx, held:)
        plain = label == "condition" ? Step::SKIPPED : Step::SKIPPED_IF
        return plain unless condition.is_a?(Conditions::Compiled)

        again, why = condition.check(item, ctx)
        again == held ? -"skipped (#{label}: #{why})" : plain
      rescue StandardError
        plain
      end
    end
  end
end
