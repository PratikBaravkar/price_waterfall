# frozen_string_literal: true

RSpec.describe PriceWaterfall do
  it "has a version number" do
    expect(PriceWaterfall::VERSION).to match(/\A\d+\.\d+\.\d+/)
  end
end
