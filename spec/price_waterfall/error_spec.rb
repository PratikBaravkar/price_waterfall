# frozen_string_literal: true

RSpec.describe PriceWaterfall::Error do
  [PriceWaterfall::ConfigurationError, PriceWaterfall::InvalidAmount, PriceWaterfall::StepError].each do |klass|
    it "is the ancestor of #{klass}" do
      expect(klass.ancestors).to include(described_class)
    end
  end

  it "is a StandardError" do
    expect(described_class.ancestors).to include(StandardError)
  end
end
