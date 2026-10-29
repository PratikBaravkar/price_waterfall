# frozen_string_literal: true

RSpec.describe PriceWaterfall::Steps::Round do
  it "rejects an unknown mode at define time" do
    expect { described_class.new(mode: :nearest) }
      .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :rounding: unknown rounding mode :nearest/)
  end

  it "rejects a bad to: at define time" do
    expect { described_class.new(to: 0) }.to raise_error(PriceWaterfall::ConfigurationError, /positive Integer/)
  end

  it "rejects a rounding mode given as the name, so it isn't silently half_up" do
    expect { described_class.new(:floor) }
      .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :floor: :floor is a rounding mode, not a name/)
  end

  it "accepts a mode name as the name when mode: is given too" do
    expect(described_class.new(:floor, mode: :floor).name).to eq(:floor)
  end

  it "rejects an invalid name" do
    expect { described_class.new("") }.to raise_error(PriceWaterfall::ConfigurationError, /step name/)
  end

  it "is named rounding by default" do
    expect(described_class.new.name).to eq(:rounding)
  end

  it "takes a name, so a pipeline can round more than once" do
    expect(described_class.new(:round_before_tax).name).to eq(:round_before_tax)
  end

  it "defaults to half_up to 1" do
    expect(described_class.new.call(4139, {}, {})).to eq([4139, "half_up to 1"])
  end

  it "rounds to a multiple of to:" do
    expect(described_class.new(mode: :half_up, to: 5).call(4139, {}, {})).to eq([4140, "half_up to 5"])
  end

  it "exposes to:" do
    expect(described_class.new(to: 5).to).to eq(5)
  end

  it "accepts a String mode and stores it as a Symbol" do
    expect(described_class.new(mode: "floor", to: 10).mode).to eq(:floor)
  end

  it "can be skipped by a condition" do
    expect(described_class.new(to: 5, condition: false).call(4139, {}, {})).to eq([4139, "skipped (condition)"])
  end
end
