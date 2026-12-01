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

    it "names the values it found when a condition tests more than one" do
      expect { compile({ item: "qty", ctx: "min", gte: 10 }) }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        "condition: needs exactly one of item, ctx, source or value, got item, ctx")
    end

    it "rejects an operator with no value" do
      expect { compile({ gte: 10 }) }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        "condition: needs exactly one of item, ctx, source or value, got none")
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

    it "rejects a String operand of an ordering operator that is not a number or a time" do
      expect { compile({ item: "qty", gte: "ten" }) }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        "condition.gte: must be a number, a Time or an ISO-8601 String with a zone " \
                        '(Z, +05:30, +0530 or +05) and a real date and time (e.g. "2026-11-27T00:00:00Z"), got "ten"')
    end

    it "rejects a nil ordering operand, which could never match" do
      expect { compile({ item: "qty", gt: nil }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Acondition\.gt: must be a number, a Time .* got nil\z/)
    end

    it "rejects a list as an ordering operand" do
      expect { compile({ item: "qty", gt: [1] }) }.to raise_error(PriceWaterfall::ConfigurationError, /got \[1\]/)
    end

    it "rejects a Date, as YAML loads it, suggesting the zoned form" do
      expect { compile({ ctx: "signup_at", lt: Date.new(2026, 1, 1) }) }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        /got #<Date>; a Date has no zone, so write "2026-01-01T00:00:00Z"\z/)
    end

    it "tells a DateTime to become a Time, keeping its time and offset" do
      expect { compile({ ctx: "at", lt: DateTime.new(2026, 1, 1, 9, 0, 0, "+05:30") }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /; pass a Time instead \(date_time\.to_time keeps/)
    end

    it "accepts an hour-only zone offset" do
      expect(compile({ ctx: "at", lt: "2026-01-01T05:00:00+05" }).call({}, { at: Time.utc(2025, 12, 31, 23) }))
        .to be(true)
    end

    it "still rejects a date alone, whose day looks like an offset" do
      expect { compile({ ctx: "at", lt: "2026-11-27" }) }.to raise_error(PriceWaterfall::ConfigurationError)
    end

    it "rejects a Date inside between:" do
      expect { compile({ ctx: "at", between: [Date.new(2026, 1, 1), "2026-02-01T00:00:00Z"] }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Acondition\.between\[0\]: .* a Date has no zone/)
    end

    it "accepts a Time operand" do
      expect(compile({ ctx: "at", lt: Time.utc(2026) }).call({}, { at: Time.utc(2025) })).to be(true)
    end

    it "reads a Float operand exactly" do
      expect(compile({ item: "weight", lte: 0.1 }).call({ weight: Rational(1, 10) }, {})).to be(true)
    end

    it "accepts a callable operand" do
      expect(compile({ item: "qty", gte: ->(_item, ctx) { ctx[:min] } }).call({ qty: 5 }, { min: 3 })).to be(true)
    end

    it "builds a literal list of Strings once, as a frozen Set" do
      operand = compile({ item: "sku", in: %w[A B] }).operand
      expect(operand.call({}, {})).to eq(Set["A", "B"]).and be_frozen
    end

    it "matches against a literal list of Strings" do
      skus = compile({ item: "sku", not_in: %w[A B] })
      expect([skus.call({ sku: "A" }, {}), skus.call({ sku: "C" }, {})]).to eq([false, true])
    end

    it "keeps a literal list of numbers as a list, so 10 matches 10.0" do
      expect(compile({ item: "qty", in: [10] }).call({ qty: 10.0 }, {})).to be(true)
    end

    it "builds a literal list of numbers once, as a frozen Array" do
      expect(compile({ item: "qty", in: [1, 2] }).operand.call({}, {})).to eq([1, 2]).and be_frozen
    end

    it "builds literal between: bounds once, as a frozen Array" do
      expect(compile({ item: "qty", between: [1, "2"] }).operand.call({}, {})).to eq([1, 2]).and be_frozen
    end

    it "checks between: bounds given as a value: literal" do
      expect { compile({ ctx: "total", between: { value: [100, 10] } }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Acondition\.between: must be \[low, high\]/)
    end

    it "accepts a callable for in:" do
      expect(compile({ item: "sku", in: ->(_item, ctx) { ctx[:skus] } }).call({ sku: "A" }, { skus: ["A"] }))
        .to be(true)
    end

    it "accepts a callable for between:" do
      expect(compile({ item: "qty", between: ->(_item, _ctx) { [1, 5] } }).call({ qty: 3 }, {})).to be(true)
    end

    it "keeps a list with a value description as a list" do
      expect(compile({ item: "sku", in: ["A", { ctx: "extra" }] }).call({ sku: "B" }, { extra: "B" })).to be(true)
    end

    it "accepts a literal Set for in:" do
      expect(compile({ item: "category", in: Set["shoes"] }).call({ category: "shoes" }, {})).to be(true)
    end

    it "keeps between: to a list of two" do
      expect { compile({ ctx: "total", between: Set[1, 2] }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Acondition\.between: must be a list of 2 values/)
    end

    it "reads a zoned timestamp operand of an ordering operator as a Time" do
      signed_up_early = compile({ ctx: "signup_at", lt: "2026-01-01T00:00:00Z" })
      expect([signed_up_early.call({}, { signup_at: Time.utc(2025, 6) }),
              signed_up_early.call({}, { signup_at: Time.utc(2026, 6) })]).to eq([true, false])
    end

    it "never converts a String time in the context" do
      expect(compile({ ctx: "signup_at", lt: "2026-01-01T00:00:00Z" }).call({}, { signup_at: "2025-06-01T00:00:00Z" }))
        .to be(false)
    end

    it "rejects a timestamp operand without a zone" do
      expect { compile({ ctx: "signup_at", lt: "2026-01-01T00:00:00" }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Acondition\.lt: must be a number, a Time or an ISO-8601/)
    end

    it "rejects a timestamp operand with an impossible date" do
      expect { compile({ ctx: "signup_at", gte: "2026-02-30T00:00:00Z" }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Acondition\.gte: .* real date/)
    end

    it "compares between two timestamps" do
      expect(compile({ ctx: "at", between: %w[2026-01-01T00:00:00Z 2026-12-31T00:00:00Z] })
               .call({}, { at: Time.utc(2026, 6) })).to be(true)
    end

    it "rejects a between: with its bounds reversed" do
      expect { compile({ ctx: "total", between: [100, 10] }) }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        "condition.between: must be [low, high], two numbers or two times with low <= high, " \
                        "got [100, 10]")
    end

    it "rejects a between: mixing a number and a time" do
      expect { compile({ ctx: "total", between: [1, "2026-01-01T00:00:00Z"] }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Acondition\.between: must be \[low, high\]/)
    end

    it "accepts equal between: bounds" do
      expect(compile({ ctx: "total", between: [10, 10] }).call({}, { total: 10 })).to be(true)
    end

    it "checks between: bounds only when both are literals" do
      expect(compile({ ctx: "total", between: [100, { ctx: "max" }] }).call({}, { total: 150, max: 200 })).to be(true)
    end

    it "accepts a between: described by one value" do
      expect(compile({ ctx: "total", between: { ctx: "range" } }).call({}, { total: 5, range: [1, 9] })).to be(true)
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

  describe "nesting" do
    def nested(levels) = (1..levels).reduce({ ctx: "a", eq: 1 }) { |inner, _| { not: inner } }

    it "allows conditions nested #{PriceWaterfall::Conditions::Compiler::MAX_DEPTH} levels deep" do
      expect(compile(nested(PriceWaterfall::Conditions::Compiler::MAX_DEPTH)).call({}, { a: 1 })).to be(true)
    end

    it "rejects deeper nesting as a configuration error instead of exhausting the stack" do
      expect { compile(nested(20_000)) }
        .to raise_error(PriceWaterfall::ConfigurationError, /conditions nest more than 32 levels deep/)
    end

    it "counts all: and any: levels too" do
      deep = (1..40).reduce({ ctx: "a", eq: 1 }) { |inner, _| { all: [{ any: [inner] }] } }
      expect { compile(deep) }.to raise_error(PriceWaterfall::ConfigurationError, /nest more than 32/)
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
