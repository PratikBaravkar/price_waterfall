# frozen_string_literal: true

RSpec.describe "PriceWaterfall::Conditions groups" do # rubocop:disable RSpec/DescribeClass
  let(:yes) { PriceWaterfall::Values::Literal.new(true) }
  let(:no) { PriceWaterfall::Values::Literal.new(false) }

  describe PriceWaterfall::Conditions::All do
    it "is true when every condition is" do
      expect(described_class.new([yes, yes]).call({}, {})).to be(true)
    end

    it "is false when one condition is not" do
      expect(described_class.new([yes, no]).call({}, {})).to be(false)
    end
  end

  describe PriceWaterfall::Conditions::Any do
    it "is true when one condition is" do
      expect(described_class.new([no, yes]).call({}, {})).to be(true)
    end

    it "is false when none is" do
      expect(described_class.new([no, no]).call({}, {})).to be(false)
    end
  end

  describe PriceWaterfall::Conditions::Negation do
    it "negates true" do
      expect(described_class.new(yes).call({}, {})).to be(false)
    end

    it "negates false" do
      expect(described_class.new(no).call({}, {})).to be(true)
    end

    it "is frozen" do
      expect(described_class.new(yes)).to be_frozen
    end
  end
end
