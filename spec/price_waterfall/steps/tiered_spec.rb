# frozen_string_literal: true

RSpec.describe PriceWaterfall::Steps::Tiered do
  let(:step) { described_class.new(:volume, { 10 => 5, 50 => 10 }, quantity: ->(item, _ctx) { item[:qty] }) }

  context "with invalid tiers" do
    it "rejects an empty Hash" do
      expect { described_class.new(:volume, {}, quantity: 1) }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        "step :volume: tiers must be a non-empty Hash, got {0 keys}")
    end

    it "rejects tiers that are not a Hash" do
      expect { described_class.new(:volume, [[10, 5]], quantity: 1) }
        .to raise_error(PriceWaterfall::ConfigurationError, /tiers must be a non-empty Hash/)
    end

    it "rejects a zero minimum" do
      expect { described_class.new(:volume, { 0 => 5 }, quantity: 1) }
        .to raise_error(PriceWaterfall::ConfigurationError, /tier minimum must be a positive Integer, got 0/)
    end

    it "rejects a fractional minimum" do
      expect { described_class.new(:volume, { 10.5 => 5 }, quantity: 1) }
        .to raise_error(PriceWaterfall::ConfigurationError, /tier minimum must be a positive Integer, got 10.5/)
    end

    it "rejects a minimum with an invalid encoding" do
      expect { described_class.new(:volume, { "1\xFF" => 5 }, quantity: 1) }
        .to raise_error(PriceWaterfall::ConfigurationError, /tier minimum must be a positive Integer/)
    end

    it "rejects a String minimum that is not an integer" do
      expect { described_class.new(:volume, { "10.5" => 5 }, quantity: 1) }
        .to raise_error(PriceWaterfall::ConfigurationError, /tier minimum must be a positive Integer, got "10.5"/)
    end

    it "rejects a zero String minimum" do
      expect { described_class.new(:volume, { "0" => 5 }, quantity: 1) }
        .to raise_error(PriceWaterfall::ConfigurationError, /got "0"/)
    end

    it "rejects a Symbol minimum that is not an integer" do
      expect { described_class.new(:volume, { abc: 5 }, quantity: 1) }
        .to raise_error(PriceWaterfall::ConfigurationError, /got :abc/)
    end

    it "rejects a minimum given as both String and Integer" do
      expect { described_class.new(:volume, { "10" => 5, 10 => 6 }, quantity: 1) }
        .to raise_error(PriceWaterfall::ConfigurationError, "step :volume: tier 10 is given more than once")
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

  context "with an invalid quantity" do
    it "rejects a literal that is not a number at define time" do
      expect { described_class.new(:volume, { 10 => 5 }, quantity: "ten") }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        'step :volume: quantity must be a number, got String "ten"')
    end

    it "rejects a callable that does not take (item, ctx)" do
      expect { described_class.new(:volume, { 10 => 5 }, quantity: -> { 60 }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :volume: callable must take \(item, ctx\)/)
    end

    it "rejects a non-numeric String at call time" do
      expect { step.call(4000, { qty: "sixty" }, {}) }
        .to raise_error(PriceWaterfall::InvalidAmount, 'step :volume: quantity must be a number, got String "sixty"')
    end

    it "rejects a negative quantity, which is bad data rather than a small order" do
      expect { step.call(4000, { qty: -3 }, {}) }
        .to raise_error(PriceWaterfall::InvalidAmount, "step :volume: quantity must be 0 or more, got -3")
    end

    it "rejects a negative literal quantity at define time" do
      expect { described_class.new(:volume, { 10 => 5 }, quantity: "-1") }
        .to raise_error(PriceWaterfall::ConfigurationError, /quantity must be 0 or more, got "-1"/)
    end

    it "accepts a zero quantity and skips" do
      expect(step.call(4000, { qty: 0 }, {})).to eq([4000, "skipped (qty 0 below 10)"])
    end

    it "rejects a String with an invalid encoding" do
      expect { step.call(4000, { qty: "6\xFF" }, {}) }.to raise_error(PriceWaterfall::InvalidAmount, /\Astep :volume:/)
    end

    it "rejects NaN" do
      expect { step.call(4000, { qty: Float::NAN }, {}) }.to raise_error(PriceWaterfall::InvalidAmount, /got Float NaN/)
    end

    it "rejects Infinity" do
      expect { step.call(4000, { qty: Float::INFINITY }, {}) }
        .to raise_error(PriceWaterfall::InvalidAmount, /got Float Infinity/)
    end

    it "rejects a Complex number" do
      expect { step.call(4000, { qty: Complex(1, 1) }, {}) }.to raise_error(PriceWaterfall::InvalidAmount, /Complex/)
    end
  end

  it "accepts a whole Float minimum such as 10.0" do
    expect(described_class.new(:volume, { 10.0 => 5 }, quantity: 1).tiers).to eq([[10, 5]])
  end

  it "accepts integer String minimums, as JSON and YAML give them" do
    expect(described_class.new(:volume, { "10" => 5, "50" => 10 }, quantity: 1).tiers).to eq([[50, 10], [10, 5]])
  end

  it "accepts integer Symbol minimums, as JSON parsed with symbolize_names gives them" do
    expect(described_class.new(:volume, { "10": 5, "50": 10 }, quantity: 1).tiers).to eq([[50, 10], [10, 5]])
  end

  it "accepts a numeric String quantity, as JSON and request params give it" do
    expect(step.call(3500, { qty: "60" }, {})).to eq([3150, "-350 (10% at qty >= 50)"])
  end

  it "parses minimums like quantities, so \"+10\" works" do
    expect(described_class.new(:volume, { "+10" => 5 }, quantity: 1).tiers).to eq([[10, 5]])
  end

  it "notes a tiny quantity exactly, not as ~0" do
    expect(described_class.new(:volume, { 1 => 5 }, quantity: Rational(1, 10_000_000)).call(100, {}, {}))
      .to eq([100, "skipped (qty 0.0000001 below 1)"])
  end

  it "notes a decimal quantity readably when skipping" do
    expect(step.call(3500, { qty: 9.5 }, {})).to eq([3500, "skipped (qty 9.5 below 10)"])
  end

  it "skips a tier whose discount rounds to 0 cents" do
    expect(step.call(9, { qty: 10 }, {})).to eq([9, "skipped (5% at qty >= 10 rounds to 0)"])
  end

  it "accepts a literal nil quantity and skips" do
    expect(described_class.new(:volume, { 10 => 5 }, quantity: nil).call(4000, {}, {}))
      .to eq([4000, "skipped (no quantity)"])
  end

  it "skips a 0% tier instead of noting a zero discount" do
    expect(described_class.new(:volume, { 1 => 0, 10 => 5 }, quantity: 3).call(4000, {}, {}))
      .to eq([4000, "skipped (0% at qty >= 1)"])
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
