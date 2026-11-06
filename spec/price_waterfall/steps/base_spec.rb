# frozen_string_literal: true

RSpec.describe PriceWaterfall::Steps::Base do
  let(:step) { described_class.new(:base, ->(item, _ctx) { item[:list_price_cents] }) }

  it "rejects an invalid literal at define time" do
    expect { described_class.new(:base, 45.99) }
      .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :base: base price must be .* got Float 45.99/)
  end

  it "rejects a negative literal at define time" do
    expect { described_class.new(:base, -1) }.to raise_error(PriceWaterfall::ConfigurationError, /got Integer -1/)
  end

  it "rejects condition:, as a pipeline always needs a starting price" do
    expect { described_class.new(:base, 4599, condition: false) }
      .to raise_error(PriceWaterfall::ConfigurationError,
                      "step :base: base can't take condition:; it is never skipped, " \
                      "as a pipeline always needs a starting price")
  end

  it "rejects operators: and clock:, which it would never use" do
    expect { described_class.new(:base, 4599, operators: { x: 1 }, clock: -> { Time.now }) }
      .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :base: base can't take clock:, operators:;/)
  end

  it "rejects even empty operators:, which it would never use" do
    expect { described_class.new(:base, 4599, operators: {}) }
      .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :base: base can't take operators:;/)
  end

  it "accepts nil for the settings it doesn't use" do
    expect(described_class.new(:base, 4599, condition: nil, clock: nil).call(0, {}, {})).to eq([4599, "base"])
  end

  it "rejects skip_if:" do
    expect { described_class.new(:base, 4599, skip_if: true) }
      .to raise_error(an_instance_of(PriceWaterfall::ConfigurationError).and(having_attributes(step: :base)))
  end

  it "rejects nil from the callable" do
    expect { step.call(0, {}, {}) }
      .to raise_error(PriceWaterfall::InvalidAmount, /\Astep :base: base price must be .* got NilClass nil/)
  end

  it "rejects a Float from the callable" do
    expect { step.call(0, { list_price_cents: 45.99 }, {}) }
      .to raise_error(PriceWaterfall::InvalidAmount, /convert to Integer cents first \(e\.g\. 45\.99 -> 4599\)\z/)
  end

  it "ignores the price passed in, even nil" do
    expect(described_class.new(:base, 4599).call(nil, {}, {})).to eq([4599, "base"])
  end

  it "sets the price from the callable" do
    expect(step.call(0, { list_price_cents: 4599 }, {})).to eq([4599, "base"])
  end

  it "sets the price from a literal" do
    expect(described_class.new(:base, 4599).call(0, {}, {})).to eq([4599, "base"])
  end

  it "accepts a zero price" do
    expect(described_class.new(:base, 0).call(0, {}, {})).to eq([0, "base"])
  end
end
