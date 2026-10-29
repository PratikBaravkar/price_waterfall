# frozen_string_literal: true

RSpec.describe PriceWaterfall::Steps::Amount do
  let(:step) { described_class.new(:loyalty, ->(_item, ctx) { ctx[:loyalty_off_cents] }) }

  it "rejects a Float literal at define time" do
    expect { described_class.new(:loyalty, 5.0) }
      .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :loyalty: amount must be .* got Float 5.0/)
  end

  it "rejects a negative amount at call time" do
    expect { step.call(4000, {}, { loyalty_off_cents: -500 }) }
      .to raise_error(PriceWaterfall::InvalidAmount, /\Astep :loyalty: amount must be .* got Integer -500/)
  end

  it "rejects a cap: that is not true or false" do
    expect { described_class.new(:loyalty, 500, cap: nil) }
      .to raise_error(PriceWaterfall::ConfigurationError, "step :loyalty: cap: must be true or false, got nil")
  end

  it "raises when the amount is larger than the price and cap: is false" do
    expect { described_class.new(:loyalty, 500, cap: false).call(300, {}, {}) }
      .to raise_error(PriceWaterfall::InvalidAmount,
                      "step :loyalty: amount 500 is more than the price 300 (cap: false)")
  end

  it "caps the price at 0 when the amount is larger than the price" do
    expect(described_class.new(:loyalty, 500).call(300, {}, {})).to eq([0, "-300 (fixed 500, capped at price)"])
  end

  it "takes the whole price without capping when the amount equals it, even with cap: false" do
    expect(described_class.new(:loyalty, 300, cap: false).call(300, {}, {})).to eq([0, "-300 (fixed)"])
  end

  it "skips a capped discount on a price that is already 0" do
    expect(described_class.new(:loyalty, 500).call(0, {}, {})).to eq([0, "skipped (price is 0)"])
  end

  it "still raises on a price of 0 when cap: is false" do
    expect { described_class.new(:loyalty, 500, cap: false).call(0, {}, {}) }
      .to raise_error(PriceWaterfall::InvalidAmount, /amount 500 is more than the price 0/)
  end

  it "caps by default" do
    expect(described_class.new(:loyalty, 500).cap).to be(true)
  end

  it "skips when the amount is nil" do
    expect(step.call(4000, {}, {})).to eq([4000, "skipped (no amount)"])
  end

  it "skips when the amount is zero" do
    expect(step.call(4000, {}, { loyalty_off_cents: 0 })).to eq([4000, "skipped (no amount)"])
  end

  it "subtracts the amount" do
    expect(step.call(4000, {}, { loyalty_off_cents: 500 })).to eq([3500, "-500 (fixed)"])
  end

  it "accepts a literal amount" do
    expect(described_class.new(:coupon, 250).call(4000, {}, {})).to eq([3750, "-250 (fixed)"])
  end
end
