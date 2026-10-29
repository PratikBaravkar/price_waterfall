# frozen_string_literal: true

RSpec.describe PriceWaterfall::Values::Literal do
  subject(:literal) { described_class.new(10) }

  it "returns its value whatever the item and context" do
    expect(literal.call({ qty: 1 }, { tier: 2 })).to eq(10)
  end

  it "returns nil when the value is nil" do
    expect(described_class.new(nil).call({}, {})).to be_nil
  end

  it "exposes the value" do
    expect(literal.value).to eq(10)
  end

  it "is frozen" do
    expect(literal).to be_frozen
  end
end
