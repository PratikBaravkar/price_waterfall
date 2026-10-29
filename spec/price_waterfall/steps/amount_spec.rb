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

  it "rejects an amount larger than the price" do
    expect { step.call(400, {}, { loyalty_off_cents: 500 }) }
      .to raise_error(PriceWaterfall::InvalidAmount, /\Astep :loyalty: result must be .* got Integer -100/)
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
