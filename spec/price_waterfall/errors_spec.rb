# frozen_string_literal: true

RSpec.describe "PriceWaterfall errors" do
  it "makes every gem error rescuable as PriceWaterfall::Error" do
    [PriceWaterfall::ConfigurationError, PriceWaterfall::InvalidAmount, PriceWaterfall::StepError].each do |klass|
      expect(klass.ancestors).to include(PriceWaterfall::Error)
    end
  end

  describe PriceWaterfall::StepError do
    it "keeps the step name and the original exception as cause" do
      error = begin
        begin
          raise ArgumentError, "boom"
        rescue ArgumentError
          raise described_class.new("step :promo failed: boom", step: :promo)
        end
      rescue described_class => e
        e
      end

      expect(error.step).to eq(:promo)
      expect(error.message).to eq("step :promo failed: boom")
      expect(error.cause).to be_an(ArgumentError)
    end
  end
end
