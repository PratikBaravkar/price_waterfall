# frozen_string_literal: true

RSpec.describe "PriceWaterfall::Conditions groups" do # rubocop:disable RSpec/DescribeClass
  def compile(data) = PriceWaterfall::Conditions::Compiler.compile(data, at: "condition")

  let(:yes) { compile({ ctx: "qty", gte: 10 }) }
  let(:no) { compile({ ctx: "group", eq: "retail" }) }
  let(:ctx) { { qty: 12, group: "staff" } }

  def why(condition) = condition.check({}, ctx).last.call

  describe PriceWaterfall::Conditions::All do
    it "is true when every condition is" do
      expect(described_class.new([yes, yes]).call({}, ctx)).to be(true)
    end

    it "is false when one condition is not" do
      expect(described_class.new([yes, no]).call({}, ctx)).to be(false)
    end

    it "gives the first failing condition as the reason" do
      expect(why(described_class.new([yes, no, no]))).to eq('ctx.group "staff" != "retail"')
    end

    it "joins every reason when all hold" do
      expect(why(described_class.new([yes, yes]))).to eq("ctx.qty 12 >= 10 and ctx.qty 12 >= 10")
    end

    it "stops at the first failing condition" do
      calls = []
      sources = { count: ->(_i, _c) { calls << 1 } }
      counted = PriceWaterfall::Conditions::Compiler.compile({ source: "count", eq: 1 }, at: "condition", sources:)
      described_class.new([no, counted]).call({}, ctx)
      expect(calls).to be_empty
    end
  end

  describe PriceWaterfall::Conditions::Any do
    it "is true when one condition is" do
      expect(described_class.new([no, yes]).call({}, ctx)).to be(true)
    end

    it "is false when none is" do
      expect(described_class.new([no, no]).call({}, ctx)).to be(false)
    end

    it "gives the first condition that holds as the reason" do
      expect(why(described_class.new([no, yes]))).to eq("ctx.qty 12 >= 10")
    end

    it "lists every reason when none holds" do
      expect(why(described_class.new([no, no])))
        .to eq('none of (ctx.group "staff" != "retail"; ctx.group "staff" != "retail")')
    end
  end

  describe PriceWaterfall::Conditions::Negation do
    it "negates true" do
      expect(described_class.new(yes).call({}, ctx)).to be(false)
    end

    it "negates false" do
      expect(described_class.new(no).call({}, ctx)).to be(true)
    end

    it "wraps the inner reason" do
      expect(why(described_class.new(yes))).to eq("not (ctx.qty 12 >= 10)")
    end

    it "is frozen" do
      expect(described_class.new(yes)).to be_frozen
    end
  end
end
