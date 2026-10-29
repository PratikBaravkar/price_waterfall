# frozen_string_literal: true

RSpec.describe PriceWaterfall::Resolver do
  describe ".build" do
    it "passes a lambda through unchanged" do
      fn = ->(item, _ctx) { item[:qty] }
      expect(described_class.build(fn)).to equal(fn)
    end

    it "passes any object responding to call through unchanged" do
      callable = Class.new { def call(_item, _ctx) = 7 }.new
      expect(described_class.build(callable)).to equal(callable)
    end

    it "wraps an Integer in a literal" do
      expect(described_class.build(10)).to be_a(PriceWaterfall::Values::Literal)
    end

    it "wraps a String so it resolves to itself" do
      expect(described_class.build("12.5").call({}, {})).to eq("12.5")
    end

    it "wraps false so a literal condition can turn a step off" do
      expect(described_class.build(false).call({}, {})).to be(false)
    end
  end
end
