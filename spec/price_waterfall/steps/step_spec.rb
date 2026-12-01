# frozen_string_literal: true

RSpec.describe PriceWaterfall::Steps::Step do
  let(:step_class) do
    Class.new(described_class) do
      def apply(cents, item, _ctx) = [item.fetch(:result, cents + 1), "plus one"]
    end
  end

  describe ".new" do
    it "can't build the abstract Step itself" do
      expect { described_class.new(:bare) }.to raise_error(PriceWaterfall::ConfigurationError, /Step is abstract/)
    end

    it "builds a subclass, as abstract! is not inherited" do
      expect(step_class.abstract?).to be(false)
    end

    it "rejects a name with an invalid encoding" do
      expect { step_class.new("bad\xFF") }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Astep name must be text that converts to UTF-8/)
    end

    it "rejects a name that can't be converted to UTF-8" do
      expect { step_class.new((+"a").force_encoding("UTF-7")) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Astep name must be text that converts to UTF-8/)
    end

    it "keeps its name in UTF-8, so the entries it makes have the same name" do
      step = step_class.new("rabais_\xC3\xA9t\xC3\xA9".b)
      expect([step.name, PriceWaterfall::Entry.new(step: step.name, before: 0, after: 0, note: "").step])
        .to eq(%i[rabais_été rabais_été])
    end

    it "converts a name in an encoding that isn't ASCII-compatible" do
      expect(step_class.new("ab".encode("UTF-16LE")).name).to eq(:ab)
    end

    it "reports an unexpected error while building as ConfigurationError naming the step" do
      expect { PriceWaterfall::Steps::Percent.new(:promo, BasicObject.new) }
        .to raise_error(an_instance_of(PriceWaterfall::ConfigurationError).and(having_attributes(step: :promo)))
    end

    it "rejects a nil name" do
      expect { step_class.new(nil) }
        .to raise_error(PriceWaterfall::ConfigurationError, "step name must be a non-blank Symbol or String, got nil")
    end

    it "rejects a name with a line break, which would break explain" do
      expect { step_class.new("a\nb") }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        'step name must not contain control characters such as line breaks, got "a\nb"')
    end

    it "rejects an empty name" do
      expect { step_class.new("") }.to raise_error(PriceWaterfall::ConfigurationError, /got ""/)
    end

    it "rejects one of the gem's value resolvers as a condition" do
      expect { step_class.new(:promo, condition: PriceWaterfall::Values::List.new([])) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :promo: condition: must be a callable/)
    end

    it "accepts a compiled condition" do
      compiled = PriceWaterfall::Conditions::Compiler.compile({ ctx: "vip", eq: true }, at: "condition")
      expect(step_class.new(:promo, condition: compiled).condition).to equal(compiled)
    end

    it "rejects a condition callable that does not take (item, ctx)" do
      expect { step_class.new(:promo, condition: ->(item) { item }) }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        /\Astep :promo: condition: callable must take \(item, ctx\)/)
    end

    it "rejects a skip_if: callable that does not take (item, ctx)" do
      expect { step_class.new(:promo, skip_if: -> { true }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :promo: skip_if: callable .* takes 0 argument/)
    end

    context "with a literal condition" do
      it "rejects a Symbol, so a typo can't discount everyone" do
        expect { step_class.new(:promo, condition: :premium?) }
          .to raise_error(PriceWaterfall::ConfigurationError,
                          "step :promo: condition: must be a callable (item, ctx), a condition Hash, true or false, " \
                          "got :premium?")
      end

      it "rejects the String \"false\"" do
        expect { step_class.new(:promo, condition: "false") }
          .to raise_error(PriceWaterfall::ConfigurationError, /condition: must be .* got "false"/)
      end

      it "rejects 0" do
        expect { step_class.new(:promo, condition: 0) }.to raise_error(PriceWaterfall::ConfigurationError, /got 0/)
      end

      it "rejects the String \"false\" for skip_if:" do
        expect { step_class.new(:promo, skip_if: "false") }
          .to raise_error(PriceWaterfall::ConfigurationError, /skip_if: must be .* got "false"/)
      end

      it "names the step on the error" do
        expect { step_class.new(:promo, condition: 0) }.to raise_error(having_attributes(step: :promo))
      end
    end

    it "rejects a whitespace-only name" do
      expect { step_class.new(" ") }.to raise_error(PriceWaterfall::ConfigurationError, /non-blank .* got " "/)
    end

    it "rejects an internal literal passed as a condition, so it can't skip the boolean check" do
      expect { step_class.new(:promo, condition: PriceWaterfall::Values::Literal.new("false")) }
        .to raise_error(PriceWaterfall::ConfigurationError, /condition: must be a callable/)
    end

    context "with arguments that don't fit the signature" do
      it "names the step for an unknown keyword" do
        expect { PriceWaterfall::Steps::Amount.new(:loyalty, 5, cpa: true) }
          .to raise_error(PriceWaterfall::ConfigurationError, "step :loyalty: unknown keyword: :cpa")
      end

      it "names the step for a missing keyword" do
        expect { PriceWaterfall::Steps::Tiered.new(:volume, { 10 => 5 }) }
          .to raise_error(an_instance_of(PriceWaterfall::ConfigurationError).and(having_attributes(step: :volume)))
      end

      it "names the class when there is no name argument" do
        expect { PriceWaterfall::Steps::Round.new(nope: 1) }
          .to raise_error(PriceWaterfall::ConfigurationError, /\APriceWaterfall::Steps::Round: unknown keyword: :nope/)
      end

      it "names the step as it would be built, in UTF-8, so error.step matches the step's name" do
        name = PriceWaterfall::Steps::Amount.new("café".b, 5).name
        expect { PriceWaterfall::Steps::Amount.new("café".b, 5, cpa: true) }
          .to raise_error(an_instance_of(PriceWaterfall::ConfigurationError)
            .and(having_attributes(step: name, message: "step :café: unknown keyword: :cpa")))
      end

      it "names the class when the name itself can't be read" do
        expect { PriceWaterfall::Steps::Amount.new("bad\xFF", 5, cpa: true) }
          .to raise_error(PriceWaterfall::ConfigurationError, /\APriceWaterfall::Steps::Amount: unknown keyword/)
      end
    end

    it "rejects an empty Symbol name" do
      expect { step_class.new(:"") }.to raise_error(PriceWaterfall::ConfigurationError)
    end

    it "converts a String name to a Symbol" do
      expect(step_class.new("promo").name).to eq(:promo)
    end

    it "returns a frozen step" do
      expect(step_class.new(:promo)).to be_frozen
    end
  end

  describe "#call" do
    it "raises NotImplementedError when a subclass does not implement apply" do
      expect { Class.new(described_class).new(:bare).call(1, {}, {}) }
        .to raise_error(NotImplementedError, /must implement #apply/)
    end

    it "freezes the note" do
      expect(step_class.new(:promo).call(10, {}, {}).last).to be_frozen
    end

    it "keeps the recorded note when the caller's String changes later" do
      note = +"floor at cost"
      step = PriceWaterfall::Steps::Custom.new(:custom) { |cents, _item, _ctx| [cents, note] }
      recorded = step.call(10, {}, {}).last
      note << "!"
      expect(recorded).to eq("floor at cost")
    end

    it "names the step on InvalidAmount" do
      expect { step_class.new(:promo).call(nil, {}, {}) }.to raise_error(having_attributes(step: :promo))
    end

    context "with an invalid input price" do
      it "rejects nil, naming the step" do
        expect { step_class.new(:promo).call(nil, {}, {}) }
          .to raise_error(PriceWaterfall::InvalidAmount,
                          "step :promo: input price must be a non-negative Integer of cents, got NilClass nil")
      end

      it "rejects a Float" do
        expect { step_class.new(:promo).call(10.5, {}, {}) }
          .to raise_error(PriceWaterfall::InvalidAmount, /\Astep :promo: input price .* got Float 10.5/)
      end

      it "rejects a negative price" do
        expect { step_class.new(:promo).call(-1, {}, {}) }.to raise_error(PriceWaterfall::InvalidAmount, /input price/)
      end
    end

    it "reports an unexpected error in the step's own code as InvalidAmount, not as user code" do
      broken = Class.new(described_class) { def apply(*) = nil.upcase }
      expect { broken.new(:broken).call(1, {}, {}) }
        .to raise_error(PriceWaterfall::InvalidAmount, /\Astep :broken: NoMethodError: undefined method/)
    end

    it "applies the step" do
      expect(step_class.new(:promo).call(10, {}, {})).to eq([11, "plus one"])
    end

    context "with an invalid result" do
      it "rejects a negative result, naming the step" do
        expect { step_class.new(:promo).call(10, { result: -1 }, {}) }
          .to raise_error(PriceWaterfall::InvalidAmount,
                          "step :promo: result must be a non-negative Integer of cents, got Integer -1")
      end

      it "rejects a Float with a conversion hint" do
        expect { step_class.new(:promo).call(10, { result: 45.99 }, {}) }
          .to raise_error(PriceWaterfall::InvalidAmount, /got Float 45.99; convert to Integer cents first/)
      end

      it "rejects a String with a conversion hint" do
        expect { step_class.new(:promo).call(10, { result: "45.99" }, {}) }
          .to raise_error(PriceWaterfall::InvalidAmount, /convert to Integer cents first \(e\.g\. 45\.99 -> 4599\)\z/)
      end

      it "rejects a BigDecimal with a conversion hint" do
        require "bigdecimal"
        expect { step_class.new(:promo).call(10, { result: BigDecimal("45.99") }, {}) }
          .to raise_error(PriceWaterfall::InvalidAmount, /got BigDecimal .*; convert/)
      end

      it "rejects a Rational without the decimal hint" do
        expect { step_class.new(:promo).call(10, { result: Rational(1, 2) }, {}) }
          .to raise_error(PriceWaterfall::InvalidAmount, /got Rational 0.5\z/)
      end

      it "rejects nil" do
        expect { step_class.new(:promo).call(10, { result: nil }, {}) }
          .to raise_error(PriceWaterfall::InvalidAmount, /got NilClass nil\z/)
      end
    end

    context "when user code raises" do
      let(:step) { step_class.new(:promo, condition: ->(_item, _ctx) { raise ArgumentError, "boom" }) }

      it "wraps the error in StepError naming the step" do
        expect { step.call(10, {}, {}) }
          .to raise_error(PriceWaterfall::StepError, "step :promo failed: ArgumentError: boom")
      end

      it "keeps the step name on the error" do
        expect { step.call(10, {}, {}) }.to raise_error(having_attributes(step: :promo))
      end

      it "keeps the original error as cause" do
        expect { step.call(10, {}, {}) }.to raise_error(having_attributes(cause: an_instance_of(ArgumentError)))
      end
    end

    it "wraps the gem's own errors raised from user code, naming the step" do
      step = step_class.new(:promo, condition: ->(*) { PriceWaterfall::Rounding.apply(10, mode: :nearest) })
      expect { step.call(10, {}, {}) }
        .to raise_error(PriceWaterfall::StepError, /\Astep :promo failed: PriceWaterfall::ConfigurationError: unknown/)
    end

    it "wraps InvalidAmount raised from user code too" do
      step = step_class.new(:promo, condition: ->(*) { PriceWaterfall::Rounding.apply(1.5, mode: :half_up) })
      expect { step.call(10, {}, {}) }.to raise_error(PriceWaterfall::StepError, /InvalidAmount: amount must be/)
    end

    context "with conditions" do
      it "skips when if: is falsy" do
        step = step_class.new(:promo, condition: ->(item, _ctx) { item[:vip] })
        expect(step.call(10, {}, {})).to eq([10, "skipped (condition)"])
      end

      it "runs when if: is truthy" do
        step = step_class.new(:promo, condition: ->(item, _ctx) { item[:vip] })
        expect(step.call(10, { vip: true }, {})).to eq([11, "plus one"])
      end

      it "skips when unless: is truthy" do
        step = step_class.new(:promo, skip_if: ->(_item, ctx) { ctx[:staff] })
        expect(step.call(10, {}, { staff: true })).to eq([10, "skipped (skip_if)"])
      end

      it "runs when unless: is falsy" do
        step = step_class.new(:promo, skip_if: ->(_item, ctx) { ctx[:staff] })
        expect(step.call(10, {}, {})).to eq([11, "plus one"])
      end

      it "skips when if: passes but unless: matches" do
        step = step_class.new(:promo, condition: true, skip_if: true)
        expect(step.call(10, {}, {})).to eq([10, "skipped (skip_if)"])
      end

      it "accepts a literal false condition" do
        expect(step_class.new(:promo, condition: false).call(10, {}, {})).to eq([10, "skipped (condition)"])
      end
    end
  end
end
