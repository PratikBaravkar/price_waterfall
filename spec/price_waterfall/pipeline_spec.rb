# frozen_string_literal: true

RSpec.describe PriceWaterfall::Pipeline do
  let(:steps) { PriceWaterfall::Steps }
  let(:base) { steps::Base.new(:base, ->(item, _ctx) { item[:price] }) }
  let(:pipeline) { described_class.new([base, steps::Percent.new(:promo, 10), steps::Round.new(to: 5)], version: "v1") }

  describe "#call" do
    let(:result) { pipeline.call({ price: 4599 }, {}) }

    it "runs every step in order and gives the final price" do
      expect(result.cents).to eq(4140)
    end

    it "records one entry per step, each starting where the previous one ended" do
      expect(result.entries.map { |entry| [entry.step, entry.before, entry.after, entry.note] })
        .to eq([[:base, 0, 4599, "base"], [:promo, 4599, 4139, "-460 (10%)"], [:rounding, 4139, 4140, "half_up to 5"]])
    end

    it "copies its version into the result" do
      expect(result.version).to eq("v1")
    end

    it "uses an empty context when none is given" do
      expect(described_class.new([steps::Base.new(:base, ->(_item, ctx) { ctx.size })]).call({}).cents).to eq(0)
    end

    it "lets an error from a step through, naming the step" do
      expect { pipeline.call({ price: -1 }, {}) }
        .to raise_error(an_instance_of(PriceWaterfall::InvalidAmount).and(having_attributes(step: :base)))
    end

    it "gives the same result each time, keeping no state between calls" do
      expect(pipeline.call({ price: 4599 }, {})).to eq(result)
    end
  end

  it "is frozen, with frozen steps" do
    expect([pipeline, pipeline.steps, *pipeline.steps]).to all(be_frozen)
  end

  it "does not freeze the caller's Array" do
    list = [base]
    described_class.new(list)
    expect(list).not_to be_frozen
  end

  it "names its steps in order" do
    expect(pipeline.names).to eq(%i[base promo rounding])
  end

  it "has no version unless given one" do
    expect(described_class.new([base]).version).to be_nil
  end

  it "keeps its version in UTF-8" do
    expect(described_class.new([base], version: "v\xFF".b).version).to eq("v�")
  end

  context "with an invalid pipeline" do
    def build(*list) = described_class.new(list)

    it "rejects a version that is not a String" do
      expect { described_class.new([base], version: 1) }
        .to raise_error(PriceWaterfall::ConfigurationError, "version must be a String or nil, got 1")
    end

    it "rejects steps that are not an Array of steps" do
      expect { described_class.new([base, :promo]) }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        "steps must be an Array of steps, got [#<PriceWaterfall::Steps::Base>, :promo]")
    end

    it "needs a step" do
      expect { build }.to raise_error(PriceWaterfall::ConfigurationError, "a pipeline needs a base step first")
    end

    it "needs a base first" do
      expect { build(steps::Percent.new(:promo, 10), base) }
        .to raise_error(PriceWaterfall::ConfigurationError, "a pipeline needs a base step first")
    end

    it "rejects a second base, naming it" do
      expect { build(base, steps::Base.new(:list, 1)) }
        .to raise_error(an_instance_of(PriceWaterfall::ConfigurationError)
          .and(having_attributes(message: ":list: only the first step can be a base", step: :list)))
    end

    it "rejects a name used twice" do
      expect { build(base, steps::Percent.new(:promo, 10), steps::Amount.new(:promo, 100)) }
        .to raise_error(PriceWaterfall::ConfigurationError, ":promo: step names must be unique")
    end

    it "rejects the unnamed rounding step before the end" do
      expect { build(base, steps::Round.new, steps::Percent.new(:promo, 10)) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\A:rounding must be the last step/)
    end

    it "keeps the name :rounding for a rounding step" do
      expect { build(base, steps::Amount.new(:rounding, 1), steps::Percent.new(:promo, 10)) }
        .to raise_error(an_instance_of(PriceWaterfall::ConfigurationError)
          .and(having_attributes(message: /\A:rounding: the name :rounding is kept for the rounding step/,
                                 step: :rounding)))
    end

    it "accepts a named rounding step anywhere" do
      expect(build(base, steps::Round.new(:pre_tax, mode: :floor, to: 10), steps::Percent.new(:promo, 10)).names)
        .to eq(%i[base pre_tax promo])
    end
  end
end
