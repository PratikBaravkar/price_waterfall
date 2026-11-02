# frozen_string_literal: true

RSpec.describe PriceWaterfall::Values::Source do
  let(:sources) { { contract_price: ->(item, ctx) { ctx.dig(:contracts, item[:sku]) } } }

  it "rejects an unknown source, listing the registered ones" do
    expect { described_class.new("nope", sources) }
      .to raise_error(PriceWaterfall::ConfigurationError, 'value: unknown source "nope" (registered: contract_price)')
  end

  it "rejects an unknown source when none are registered" do
    expect { described_class.new("nope", {}, at: "steps[1].value") }
      .to raise_error(PriceWaterfall::ConfigurationError, 'steps[1].value: unknown source "nope"')
  end

  it "rejects a name that is not a String or Symbol" do
    expect { described_class.new(1, sources) }
      .to raise_error(PriceWaterfall::ConfigurationError, "value: source must be a name, got 1")
  end

  it "rejects a registered value that is not callable" do
    expect { described_class.new(:fixed, { fixed: 10 }) }
      .to raise_error(PriceWaterfall::ConfigurationError, 'value: source "fixed" is not callable, got 10')
  end

  it "rejects a callable that does not take (item, ctx)" do
    expect { described_class.new(:now, { now: -> { 1 } }) }
      .to raise_error(PriceWaterfall::ConfigurationError, /\Avalue: source "now": callable must take \(item, ctx\)/)
  end

  it "rejects sources that are not a Hash" do
    expect { described_class.new(:a, [1]) }
      .to raise_error(PriceWaterfall::ConfigurationError, /\Avalue: sources: must be a Hash of name => callable/)
  end

  it "finds a source registered under a String name" do
    expect(described_class.new(:price, { "price" => ->(_item, _ctx) { 5 } }).name).to eq(:price)
  end

  it "calls the registered source with the item and context" do
    expect(described_class.new("contract_price", sources).call({ sku: "A" }, { contracts: { "A" => 3900 } }))
      .to eq(3900)
  end

  it "is frozen" do
    expect(described_class.new(:contract_price, sources)).to be_frozen
  end
end
