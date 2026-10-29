# frozen_string_literal: true

RSpec.describe PriceWaterfall::Steps::Custom do
  let(:step) do
    described_class.new(:min_margin, ->(cents, item, _ctx) { [[cents, item[:cost_cents]].max, "floor at cost"] })
  end

  it "rejects a callable and a block together" do
    expect { described_class.new(:c, ->(*) { [1, ""] }) { |cents, _item, _ctx| [cents, ""] } }
      .to raise_error(PriceWaterfall::ConfigurationError, "step :c: takes a callable or a block, not both")
  end

  it "rejects false together with a block instead of ignoring it" do
    expect { described_class.new(:c, false) { |cents, _item, _ctx| [cents, ""] } }
      .to raise_error(PriceWaterfall::ConfigurationError, /not both/)
  end

  it "rejects a lambda that does not take (cents, item, ctx)" do
    expect { described_class.new(:c, ->(cents, _item) { [cents, ""] }) }
      .to raise_error(PriceWaterfall::ConfigurationError,
                      "step :c: callable must take (cents, item, ctx), but it takes 2 arguments")
  end

  it "rejects a missing callable and block" do
    expect { described_class.new(:c) }.to raise_error(PriceWaterfall::ConfigurationError, /needs a block or callable/)
  end

  it "rejects a callable that does not respond to call" do
    expect { described_class.new(:min_margin, 5) }
      .to raise_error(PriceWaterfall::ConfigurationError, "step :min_margin: needs a block or callable, got 5")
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

  it "accepts a block" do
    step = described_class.new(:noop) { |cents, _item, _ctx| [cents, "unchanged"] }
    expect(step.call(1000, {}, {})).to eq([1000, "unchanged"])
  end

  it "keeps the block as its callable" do
    expect(described_class.new(:noop) { |cents, _item, _ctx| [cents, ""] }.callable).to be_a(Proc)
  end
end
