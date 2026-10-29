# frozen_string_literal: true

RSpec.describe PriceWaterfall::Steps::Callable do
  let(:step_class) do
    Class.new(described_class) do
      def apply(cents, item, ctx) = [cents + value(item, ctx), "added"]
    end
  end

  it "wraps a literal input in a resolver" do
    expect(step_class.new(:extra, 5).resolver).to be_a(PriceWaterfall::Values::Literal)
  end

  it "keeps a callable input as the resolver" do
    fn = ->(item, _ctx) { item[:extra] }
    expect(step_class.new(:extra, fn).resolver).to equal(fn)
  end

  it "resolves a literal value" do
    expect(step_class.new(:extra, 5).call(10, {}, {})).to eq([15, "added"])
  end

  it "resolves a callable with the item and context" do
    step = step_class.new(:extra, ->(item, ctx) { item[:a] + ctx[:b] })
    expect(step.call(10, { a: 1 }, { b: 2 })).to eq([13, "added"])
  end

  it "checks and converts a literal once, when the step is built" do
    percent = PriceWaterfall::Steps::Percent.new(:promo, "12.5")
    expect(percent.resolver.value).to eq(Rational(25, 2))
  end

  it "rejects a callable that does not take (item, ctx)" do
    expect { step_class.new(:extra, -> { 5 }) }
      .to raise_error(PriceWaterfall::ConfigurationError,
                      "step :extra: callable must take (item, ctx), but it takes 0 arguments")
  end

  it "can't be built itself, being abstract" do
    expect { described_class.new(:extra, 5) }.to raise_error(PriceWaterfall::ConfigurationError, /is abstract/)
  end

  it "turns an unexpected error from the value check into InvalidAmount naming the step" do
    fussy = Class.new(step_class) { def check_value(value) = value.fetch(:x) }
    expect { fussy.new(:extra, ->(_item, _ctx) { {} }).call(10, {}, {}) }
      .to raise_error(PriceWaterfall::InvalidAmount, /\Astep :extra: KeyError: key not found/)
  end

  it "passes condition options on to Step" do
    expect(step_class.new(:extra, 5, condition: false).call(10, {}, {})).to eq([10, "skipped (condition)"])
  end
end
