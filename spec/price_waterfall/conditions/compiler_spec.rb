# frozen_string_literal: true

RSpec.describe PriceWaterfall::Conditions::Compiler do
  def compile(data, **) = described_class.compile(data, at: "condition", **)

  context "with a malformed condition" do
    it "rejects something that is not a Hash" do
      expect { compile("qty >= 10") }
        .to raise_error(PriceWaterfall::ConfigurationError, 'condition: must be a Hash, got "qty >= 10"')
    end

    it "rejects an unknown operator as an unknown key" do
      expect { compile({ "ctx" => "channel", "equals" => "wholesale" }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Acondition: unknown key "equals"/)
    end

    it "rejects a condition with no operator" do
      expect { compile({ item: "qty" }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /needs exactly one operator .* got none/)
    end

    it "rejects two operators" do
      expect { compile({ item: "qty", gt: 1, lt: 5 }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /needs exactly one operator .* got gt, lt/)
    end

    it "rejects an operator with no value" do
      expect { compile({ gte: 10 }) }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        /\Acondition: needs exactly one of item, ctx, source or value/)
    end

    it "rejects arg: without op:" do
      expect { compile({ item: "qty", eq: 1, arg: 2 }) }
        .to raise_error(PriceWaterfall::ConfigurationError, "condition: arg only works with op")
    end

    it "rejects all: combined with other keys" do
      expect { compile({ all: [{ item: "qty", gt: 1 }], item: "qty" }) }
        .to raise_error(PriceWaterfall::ConfigurationError, "condition: all can't be combined with other keys")
    end

    it "rejects an empty all:" do
      expect { compile({ all: [] }) }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        "condition.all: must be a non-empty list of conditions, got []")
    end

    it "rejects any: that is not a list" do
      expect { compile({ any: { item: "qty", gt: 1 } }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Acondition\.any: must be a non-empty list/)
    end

    it "names the nested position of a problem" do
      expect { compile({ all: [{ item: "qty", gt: 1 }, { not: { ctx: "group", equals: "staff" } }] }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Acondition\.all\[1\]\.not: unknown key "equals"/)
    end

    it "rejects present: other than true" do
      expect { compile({ ctx: "coupon", present: false }) }
        .to raise_error(PriceWaterfall::ConfigurationError, "condition.present: must be true, got false")
    end

    it "rejects in: that is not a list" do
      expect { compile({ item: "category", in: "shoes" }) }
        .to raise_error(PriceWaterfall::ConfigurationError, 'condition.in: must be a list, got "shoes"')
    end

    it "rejects between: without exactly two values" do
      expect { compile({ ctx: "total", between: [1] }) }
        .to raise_error(PriceWaterfall::ConfigurationError, "condition.between: must be a list of 2 values, got [1]")
    end

    it "names a bad description inside a list" do
      expect { compile({ ctx: "total", between: [1, { ctx: "" }] }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Acondition\.between\[1\]: ctx path/)
    end

    it "rejects an unknown registered operator" do
      expect { compile({ ctx: "customer", op: "is_vip" }) }
        .to raise_error(PriceWaterfall::ConfigurationError, 'condition: unknown operator "is_vip"')
    end
  end

  describe "comparisons" do
    it "compiles item: with an operator" do
      expect(compile({ "item" => "qty", "gte" => 10 }).call({ qty: 12 }, {})).to be(true)
    end

    it "compiles ctx: with a dotted path" do
      expect(compile({ ctx: "customer.group", not_eq: "staff" }).call({}, { customer: { group: "retail" } }))
        .to be(true)
    end

    it "reads a number-looking String operand of an ordering operator as a number" do
      expect(compile({ item: "qty", gte: "10" }).call({ qty: 12 }, {})).to be(true)
    end

    it "reads number-looking Strings inside between: as numbers" do
      expect(compile({ ctx: "total", between: %w[100 200] }).call({}, { total: 150 })).to be(true)
    end

    it "rejects a String operand of an ordering operator that is not a number" do
      expect { compile({ item: "qty", gte: "ten" }) }
        .to raise_error(PriceWaterfall::ConfigurationError, 'condition.gte: must be a number, got "ten"')
    end

    it "names the position of a bad String inside between:" do
      expect { compile({ ctx: "total", between: ["1", "2\xFF"] }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Acondition\.between\[1\]: must be a number/)
    end

    it "keeps a number-looking String operand of eq: as a String" do
      expect(compile({ item: "code", eq: "10" }).call({ code: 10 }, {})).to be(false)
    end

    it "never converts the item's own value" do
      expect(compile({ item: "qty", gte: 10 }).call({ qty: "12" }, {})).to be(false)
    end

    it "compares with an operand read from the context" do
      expect(compile({ item: "qty", gte: { ctx: "min_qty" } }).call({ qty: 9 }, { min_qty: 10 })).to be(false)
    end

    it "accepts in: with a list read from the context" do
      expect(compile({ item: "sku", in: { ctx: "eligible" } }).call({ sku: "A" }, { eligible: %w[A B] })).to be(true)
    end

    it "accepts in: with descriptions inside the list" do
      expect(compile({ item: "sku", in: ["A", { ctx: "extra" }] }).call({ sku: "Z" }, { extra: "Z" })).to be(true)
    end

    it "compiles present:" do
      expect(compile({ ctx: "coupon_code", present: true }).call({}, { coupon_code: "SAVE10" })).to be(true)
    end

    it "tests a registered source" do
      condition = compile({ source: "segment", eq: "b2b" }, sources: { segment: ->(_item, ctx) { ctx[:seg] } })
      expect(condition.call({}, { seg: "b2b" })).to be(true)
    end
  end

  describe "groups" do
    let(:eligible) do
      compile({ "all" => [{ "item" => "category", "in" => %w[apparel shoes] },
                          { "ctx" => "customer.group", "not_eq" => "staff" }] })
    end

    it "compiles all: as true when every condition holds" do
      expect(eligible.call({ category: "shoes" }, { customer: { group: "retail" } })).to be(true)
    end

    it "compiles all: as false when one does not" do
      expect(eligible.call({ category: "shoes" }, { customer: { group: "staff" } })).to be(false)
    end

    it "compiles any:" do
      expect(compile({ any: [{ ctx: "channel", eq: "b2b" }, { item: "qty", gte: 50 }] }).call({ qty: 60 }, {}))
        .to be(true)
    end

    it "compiles not:" do
      expect(compile({ not: { ctx: "channel", eq: "b2b" } }).call({}, { channel: "b2b" })).to be(false)
    end
  end

  describe "registered operators" do
    let(:operators) { { is_vip: ->(customer, _arg) { customer[:vip] } } }

    it "compiles op:" do
      expect(compile({ ctx: "customer", op: "is_vip" }, operators:).call({}, { customer: { vip: true } }))
        .to be(true)
    end

    it "passes arg:" do
      over = compile({ ctx: "spend", op: "over", arg: 100 }, operators: { over: ->(spend, limit) { spend > limit } })
      expect(over.call({}, { spend: 150 })).to be(true)
    end
  end
end
