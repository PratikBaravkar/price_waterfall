# frozen_string_literal: true

RSpec.describe PriceWaterfall::Values::List do
  let(:list) do
    described_class.new([PriceWaterfall::Values::Literal.new(1), PriceWaterfall::Resolver.build({ ctx: "max" })])
  end

  it "resolves every entry" do
    expect(list.call({}, { max: 9 })).to eq([1, 9])
  end

  it "is frozen, entries included" do
    expect(list.entries).to be_frozen
  end
end
