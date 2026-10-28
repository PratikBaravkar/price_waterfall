# frozen_string_literal: true

RSpec.describe PriceWaterfall::StepError do
  def raise_wrapped
    raise ArgumentError, "boom"
  rescue ArgumentError
    raise described_class.new("step :promo failed: boom", step: :promo)
  end

  it "keeps the message" do
    expect { raise_wrapped }.to raise_error(described_class, "step :promo failed: boom")
  end

  it "keeps the step name" do
    expect { raise_wrapped }.to raise_error(having_attributes(step: :promo))
  end

  it "keeps the original exception as cause" do
    expect { raise_wrapped }.to raise_error(having_attributes(cause: an_instance_of(ArgumentError)))
  end

  it "has no step when none is given" do
    expect(described_class.new("failed").step).to be_nil
  end
end
