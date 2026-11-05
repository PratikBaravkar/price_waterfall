# frozen_string_literal: true

RSpec.describe "PriceWaterfall::Conditions groups" do # rubocop:disable RSpec/DescribeClass
  def compile(data) = PriceWaterfall::Conditions::Compiler.compile(data, at: "condition")

  let(:yes) { compile({ ctx: "qty", gte: 10 }) }
  let(:no) { compile({ ctx: "group", eq: "retail" }) }
  let(:ctx) { { qty: 12, group: "staff" } }

  def why(condition) = condition.check({}, ctx).last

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

    it "joins every failure, each a fact, with and when none holds" do
      expect(why(described_class.new([no, no])))
        .to eq('ctx.group "staff" != "retail" and ctx.group "staff" != "retail"')
    end

    it "counts the reasons past the first few" do
      expect(why(described_class.new([no] * 5)).scan("!=").size).to eq(3)
    end

    it "ends a long list of reasons with how many more there were" do
      expect(why(described_class.new([no] * 5))).to end_with(" and 2 more")
    end
  end

  describe "plain callable children" do
    let(:never) { ->(_item, _ctx) { false } }

    it "explains an all: with a callable child" do
      expect(PriceWaterfall::Conditions::All.new([never]).check({}, ctx)).to eq([false, "callable did not hold"])
    end

    it "explains an any: with a callable child" do
      expect(PriceWaterfall::Conditions::Any.new([->(_i, _c) { 1 }]).check({}, ctx)).to eq([true, "callable held"])
    end

    it "explains a not: with a callable child" do
      expect(PriceWaterfall::Conditions::Negation.new(never).check({}, ctx)).to eq([true, "callable did not hold"])
    end

    it "rejects an empty group, which would hold without a reason" do
      expect { PriceWaterfall::Conditions::Any.new([]) }
        .to raise_error(PriceWaterfall::ConfigurationError, "any needs at least one condition")
    end

    it "names an empty group by its kind, even for an anonymous subclass" do
      expect { Class.new(PriceWaterfall::Conditions::All).new([]) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Aall needs at least one condition/)
    end

    it "rejects conditions that are not an Array, such as a Set" do
      expect { PriceWaterfall::Conditions::All.new(Set[never]) }
        .to raise_error(PriceWaterfall::ConfigurationError, "all conditions must be an Array, got [#<Proc>]")
    end

    it "keeps the conditions as given in its reader" do
      expect(PriceWaterfall::Conditions::All.new([never]).conditions.first).to equal(never)
    end

    it "keeps the condition as given in Negation's reader" do
      expect(PriceWaterfall::Conditions::Negation.new(never).condition).to equal(never)
    end

    it "labels a literal child by its value" do
      expect(PriceWaterfall::Conditions::All.new([PriceWaterfall::Values::Literal.new(false)]).check({}, ctx))
        .to eq([false, "false did not hold"])
    end

    it "labels a path child by its path" do
      flag = PriceWaterfall::Resolver.build({ ctx: "flag" })
      expect(PriceWaterfall::Conditions::Any.new([flag]).check({}, { flag: true })).to eq([true, "ctx.flag held"])
    end

    it "runs a callable child as user code, so a step blames it" do
      step = Class.new(PriceWaterfall::Steps::Percent).new(
        :p, 10, condition: PriceWaterfall::Conditions::All.new([->(_i, _c) { raise "boom" }])
      )
      expect { step.call(100, {}, {}) }.to raise_error(PriceWaterfall::StepError, "step :p failed: RuntimeError: boom")
    end
  end

  describe PriceWaterfall::Conditions::Negation do
    it "negates true" do
      expect(described_class.new(yes).call({}, ctx)).to be(false)
    end

    it "negates false" do
      expect(described_class.new(no).call({}, ctx)).to be(true)
    end

    it "passes the inner reason through, as it is already a fact" do
      expect([why(described_class.new(yes)), why(described_class.new(no))])
        .to eq(["ctx.qty 12 >= 10", 'ctx.group "staff" != "retail"'])
    end

    it "is frozen" do
      expect(described_class.new(yes)).to be_frozen
    end
  end
end
