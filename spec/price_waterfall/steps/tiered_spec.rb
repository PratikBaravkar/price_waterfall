# frozen_string_literal: true

RSpec.describe PriceWaterfall::Steps::Tiered do
  let(:step) { described_class.new(:volume, { 10 => 5, 50 => 10 }, quantity: ->(item, _ctx) { item[:qty] }) }

  context "with invalid tiers" do
    it "rejects an empty Hash" do
      expect { described_class.new(:volume, {}, quantity: 1) }
        .to raise_error(PriceWaterfall::ConfigurationError, "step :volume: tiers must be a non-empty Hash, got {}")
    end

    it "rejects tiers that are not a Hash" do
      expect { described_class.new(:volume, [[10, 5]], quantity: 1) }
        .to raise_error(PriceWaterfall::ConfigurationError, /tiers must be a non-empty Hash/)
    end

    it "rejects a zero minimum" do
      expect { described_class.new(:volume, { 0 => 5 }, quantity: 1) }
        .to raise_error(PriceWaterfall::ConfigurationError, /tier minimum must be a positive Integer, got 0/)
    end

    it "rejects a String minimum" do
      expect { described_class.new(:volume, { "10" => 5 }, quantity: 1) }
        .to raise_error(PriceWaterfall::ConfigurationError, /tier minimum must be a positive Integer, got "10"/)
    end

    it "rejects a percentage outside 0..100" do
      expect { described_class.new(:volume, { 10 => 120 }, quantity: 1) }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        "step :volume: tier 10: percentage must be between 0 and 100, got 120")
    end

    it "rejects a missing percentage" do
      expect { described_class.new(:volume, { 10 => nil }, quantity: 1) }
        .to raise_error(PriceWaterfall::ConfigurationError, "step :volume: tier 10: percentage is missing")
    end
  end

  it "rejects a quantity that is not a number" do
    expect { step.call(4000, { qty: "60" }, {}) }
      .to raise_error(PriceWaterfall::InvalidAmount, 'step :volume: quantity must be a number, got String "60"')
  end

  it "skips when the quantity is nil" do
    expect(step.call(4000, {}, {})).to eq([4000, "skipped (no quantity)"])
  end

  it "skips below the lowest tier" do
    expect(step.call(4139, { qty: 4 }, {})).to eq([4139, "skipped (qty 4 below 10)"])
  end

  it "applies the matching tier at its exact minimum" do
    expect(step.call(4000, { qty: 10 }, {})).to eq([3800, "-200 (5% at qty >= 10)"])
  end

  it "picks the highest matching tier" do
    expect(step.call(3500, { qty: 60 }, {})).to eq([3150, "-350 (10% at qty >= 50)"])
  end

  it "sorts tiers given in any order" do
    expect(described_class.new(:volume, { 50 => 10, 10 => 5 }, quantity: 60).call(3500, {}, {}))
      .to eq([3150, "-350 (10% at qty >= 50)"])
  end

  it "accepts a Rational quantity" do
    expect(step.call(4000, { qty: Rational(21, 2) }, {})).to eq([3800, "-200 (5% at qty >= 10)"])
  end

  it "keeps tiers highest minimum first, frozen" do
    expect(step.tiers).to eq([[50, 10], [10, 5]]).and be_frozen
  end
end
