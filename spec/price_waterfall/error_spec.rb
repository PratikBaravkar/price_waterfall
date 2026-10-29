# frozen_string_literal: true

RSpec.describe PriceWaterfall::Error do
  [PriceWaterfall::ConfigurationError, PriceWaterfall::InvalidAmount, PriceWaterfall::StepError].each do |klass|
    it "is the ancestor of #{klass}" do
      expect(klass.ancestors).to include(described_class)
    end
  end

  it "has no step by default" do
    expect(described_class.new("bad").step).to be_nil
  end

  it "keeps the step it belongs to" do
    expect(PriceWaterfall::InvalidAmount.new("bad", step: :promo).step).to eq(:promo)
  end

  it "is a StandardError" do
    expect(described_class.ancestors).to include(StandardError)
  end
end
