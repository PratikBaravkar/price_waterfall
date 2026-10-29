# frozen_string_literal: true

RSpec.describe PriceWaterfall::Steps::PercentageChange do
  it "raises NotImplementedError when a subclass does not say which direction it changes" do
    expect { Class.new(described_class).new(:bare, 10).call(100, {}, {}) }
      .to raise_error(NotImplementedError, /must implement #increase\?/)
  end

  it "is the shared parent of Percent and Surcharge, which are not each other" do
    expect(PriceWaterfall::Steps::Surcharge.new(:fee, 5)).not_to be_a(PriceWaterfall::Steps::Percent)
  end
end
