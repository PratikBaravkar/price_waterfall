# frozen_string_literal: true

RSpec.describe PriceWaterfall::StepError do
  subject(:error) do
    raise ArgumentError, "boom"
  rescue ArgumentError
    begin
      raise described_class.new("step :promo failed: boom", step: :promo)
    rescue described_class => e
      e
    end
  end

  it "keeps the step name" do
    expect(error.step).to eq(:promo)
  end

  it "keeps the message" do
    expect(error.message).to eq("step :promo failed: boom")
  end

  it "keeps the original exception as cause" do
    expect(error.cause).to be_an(ArgumentError)
  end

  it "has no step when none is given" do
    expect(described_class.new("failed").step).to be_nil
  end
end
