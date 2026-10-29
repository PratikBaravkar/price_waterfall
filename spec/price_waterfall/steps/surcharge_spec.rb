# frozen_string_literal: true

RSpec.describe PriceWaterfall::Steps::Surcharge do
  let(:step) { described_class.new(:small_order, ->(item, _ctx) { 5 if item[:qty] < 2 }) }

  it "rejects an invalid literal at define time" do
    expect { described_class.new(:fee, "five") }
      .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :fee: percentage must be a number/)
  end

  it "rejects a negative percentage at call time" do
    expect { described_class.new(:fee, ->(*) { -5 }).call(4599, {}, {}) }
      .to raise_error(PriceWaterfall::InvalidAmount, "step :fee: percentage must be 0 or more, got -5")
  end

  it "allows a surcharge above 100%" do
    expect(described_class.new(:markup, 150).call(1000, {}, {})).to eq([2500, "+1500 (150%)"])
  end

  it "skips when the percentage is nil" do
    expect(step.call(4599, { qty: 3 }, {})).to eq([4599, "skipped (no percentage)"])
  end

  it "skips when the percentage is zero" do
    expect(described_class.new(:fee, 0).call(4599, {}, {})).to eq([4599, "skipped (no percentage)"])
  end

  it "adds the surcharge rounded half up" do
    expect(step.call(4599, { qty: 1 }, {})).to eq([4829, "+230 (5%)"])
  end

  it "converts a Float percentage exactly" do
    expect(described_class.new(:fee, 2.5).call(4000, {}, {})).to eq([4100, "+100 (2.5%)"])
  end
end
