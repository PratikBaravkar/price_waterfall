# frozen_string_literal: true

RSpec.describe PriceWaterfall::Steps::Custom do
  let(:step) do
    described_class.new(:min_margin, ->(cents, item, _ctx) { [[cents, item[:cost_cents]].max, "floor at cost"] })
  end

  it "rejects a callable that does not respond to call" do
    expect { described_class.new(:min_margin, nil) }
      .to raise_error(PriceWaterfall::ConfigurationError, "step :min_margin: needs a block or callable, got nil")
  end

  it "rejects a result that is not an Array" do
    expect { described_class.new(:bad, ->(*) { 10 }).call(5, {}, {}) }
      .to raise_error(PriceWaterfall::InvalidAmount, "step :bad: must return [Integer cents, String note], got 10")
  end

  it "rejects an Array of the wrong size" do
    expect { described_class.new(:bad, ->(*) { [10] }).call(5, {}, {}) }
      .to raise_error(PriceWaterfall::InvalidAmount, /got \[10\]/)
  end

  it "rejects a note that is not a String" do
    expect { described_class.new(:bad, ->(*) { [10, :note] }).call(5, {}, {}) }
      .to raise_error(PriceWaterfall::InvalidAmount, /got \[10, :note\]/)
  end

  it "rejects cents that are not an Integer" do
    expect { described_class.new(:bad, ->(*) { [10.5, "note"] }).call(5, {}, {}) }
      .to raise_error(PriceWaterfall::InvalidAmount, /\Astep :bad: result must be .* got Float 10.5/)
  end

  it "wraps errors raised by the callable" do
    expect { described_class.new(:bad, ->(*) { raise KeyError, "missing" }).call(5, {}, {}) }
      .to raise_error(PriceWaterfall::StepError, "step :bad failed: KeyError: missing")
  end

  it "uses the callable's price and note" do
    expect(step.call(1000, { cost_cents: 1200 }, {})).to eq([1200, "floor at cost"])
  end

  it "accepts a block converted to a proc" do
    step = described_class.new(:noop, proc { |cents, _item, _ctx| [cents, "unchanged"] })
    expect(step.call(1000, {}, {})).to eq([1000, "unchanged"])
  end
end
