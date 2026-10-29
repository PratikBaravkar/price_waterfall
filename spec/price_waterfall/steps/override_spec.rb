# frozen_string_literal: true

RSpec.describe PriceWaterfall::Steps::Override do
  let(:step) { described_class.new(:price_list, ->(item, ctx) { ctx.dig(:price_list, item[:sku]) }) }

  it "rejects an invalid literal at define time" do
    expect { described_class.new(:price_list, "40.00") }
      .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :price_list: override price must be/)
  end

  it "rejects a negative price" do
    expect { step.call(4599, { sku: "A" }, { price_list: { "A" => -1 } }) }
      .to raise_error(PriceWaterfall::InvalidAmount, /\Astep :price_list: override price .* got Integer -1/)
  end

  it "leaves the price unchanged when the value is nil" do
    expect(step.call(4599, { sku: "A" }, { price_list: {} })).to eq([4599, "no override"])
  end

  it "replaces the price and notes the old one" do
    expect(step.call(4599, { sku: "A" }, { price_list: { "A" => 4000 } })).to eq([4000, "override (was 4599)"])
  end

  it "accepts a literal price" do
    expect(described_class.new(:fixed, 1000).call(4599, {}, {})).to eq([1000, "override (was 4599)"])
  end

  it "accepts a literal nil" do
    expect(described_class.new(:none, nil).call(4599, {}, {})).to eq([4599, "no override"])
  end
end
