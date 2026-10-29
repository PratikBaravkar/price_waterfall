# frozen_string_literal: true

RSpec.describe PriceWaterfall::Steps::Percent do
  let(:step) { described_class.new(:customer_tier, ->(_item, ctx) { ctx[:tier_discount] }) }

  it "rejects an out-of-range literal at define time" do
    expect { described_class.new(:promo, 150) }
      .to raise_error(PriceWaterfall::ConfigurationError, "step :promo: percentage must be between 0 and 100, got 150")
  end

  it "rejects a negative percentage at call time" do
    expect { step.call(4599, {}, { tier_discount: -10 }) }
      .to raise_error(PriceWaterfall::InvalidAmount, /\Astep :customer_tier: percentage must be between 0 and 100/)
  end

  it "still caps a discount at 100%, unlike a surcharge" do
    expect { described_class.new(:promo, 150) }.to raise_error(PriceWaterfall::ConfigurationError, /between 0 and 100/)
  end

  it "rejects a percentage above 100 at call time" do
    expect { step.call(4599, {}, { tier_discount: 101 }) }.to raise_error(PriceWaterfall::InvalidAmount)
  end

  it "skips when the percentage is nil" do
    expect(step.call(4599, {}, {})).to eq([4599, "skipped (no percentage)"])
  end

  it "skips when the percentage is zero" do
    expect(step.call(4599, {}, { tier_discount: 0 })).to eq([4599, "skipped (no percentage)"])
  end

  it "subtracts the discount rounded half up" do
    expect(step.call(4599, {}, { tier_discount: 10 })).to eq([4139, "-460 (10%)"])
  end

  it "converts a Float percentage exactly" do
    expect(step.call(4000, {}, { tier_discount: 12.5 })).to eq([3500, "-500 (12.5%)"])
  end

  it "accepts a numeric String literal" do
    expect(described_class.new(:promo, "12.5").call(4000, {}, {})).to eq([3500, "-500 (12.5%)"])
  end

  it "skips when the discount rounds to 0 cents" do
    expect(described_class.new(:promo, 1).call(40, {}, {})).to eq([40, "skipped (1% rounds to 0)"])
  end

  it "takes the whole price at 100%" do
    expect(described_class.new(:free, 100).call(4599, {}, {})).to eq([0, "-4599 (100%)"])
  end
end
