# frozen_string_literal: true

RSpec.describe "Steps with data inputs" do # rubocop:disable RSpec/DescribeClass
  def steps = PriceWaterfall::Steps

  let(:black_friday) do
    steps::Percent.new(:black_friday, 20,
                       condition: { "all" => [{ "item" => "category", "in" => %w[apparel shoes] },
                                              { "ctx" => "customer.group", "not_eq" => "staff" }] },
                       starts_at: "2026-11-27T00:00:00Z", ends_at: "2026-12-01T00:00:00Z")
  end
  let(:shopper) { { customer: { group: "retail" } } }
  let(:sale_day) { Time.utc(2026, 11, 28) }

  describe "values" do
    it "reads an override from the context by the item's SKU" do
      step = steps::Override.new(:price_list, { ctx: "price_list", key: { item: "sku" } })
      expect(step.call(4599, { sku: "TEE-1" },
                       { price_list: { "TEE-1" => 4000 } })).to eq([4000, "override (was 4599)"])
    end

    it "reads a percentage from the context" do
      expect(steps::Percent.new(:tier, { ctx: "tier_discount" }).call(4599, {}, { tier_discount: 10 }))
        .to eq([4139, "-460 (10%)"])
    end

    it "skips when the path is missing" do
      expect(steps::Percent.new(:tier, { ctx: "tier_discount" }).call(4599, {}, {}))
        .to eq([4599, "skipped (no percentage)"])
    end

    it "reads a tiered quantity from the item" do
      step = steps::Tiered.new(:volume, { "10" => 5, "50" => 10 }, quantity: { item: "qty" })
      expect(step.call(3500, { qty: 60 }, {})).to eq([3150, "-350 (10% at qty >= 50)"])
    end

    it "uses a registered source" do
      step = steps::Base.new(:base, { source: "list_price" }, sources: { list_price: ->(item, _ctx) { item[:cents] } })
      expect(step.call(0, { cents: 4599 }, {})).to eq([4599, "base"])
    end

    it "names the input in errors about its description" do
      expect { steps::Tiered.new(:volume, { 10 => 5 }, quantity: { itme: "qty" }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :volume: quantity: unknown key "itme"/)
    end

    it "wraps errors from a registered source as user code" do
      step = steps::Percent.new(:p, { source: "boom" }, sources: { boom: ->(_item, _ctx) { raise KeyError, "nope" } })
      expect { step.call(100, {}, {}) }.to raise_error(PriceWaterfall::StepError, "step :p failed: KeyError: nope")
    end

    it "rejects a source name that is not a String or Symbol" do
      expect { steps::Percent.new(:p, 10, sources: { 1 => ->(_i, _c) {} }) }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        "step :p: sources: names must be Strings or Symbols with a valid encoding, got 1")
    end

    it "rejects a source name with an invalid encoding" do
      expect { steps::Percent.new(:p, 10, sources: { "\xFF" => ->(_i, _c) {} }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :p: sources: names must be .* valid encoding/)
    end

    it "rejects an operator name that is not a String or Symbol in a direct lookup" do
      expect { PriceWaterfall::Conditions::Custom.new(nil, :a, nil, { nil => ->(_v, _a) {} }, at: "if") }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        /\Aif: operators: names must be Strings or Symbols.* got nil\z/)
    end

    it "rejects sources: registering a name twice" do
      expect { steps::Percent.new(:p, 10, sources: { "a" => ->(_i, _c) {}, a: ->(_i, _c) {} }) }
        .to raise_error(PriceWaterfall::ConfigurationError, 'step :p: sources: "a" is registered more than once')
    end

    it "takes a literal Hash for a registered operator's arg under value:" do
      step = steps::Percent.new(:promo, 10,
                                condition: { item: "qty", op: "within", arg: { value: { min: 1, max: 5 } } },
                                operators: { within: ->(qty, range) { qty.between?(range[:min], range[:max]) } })
      expect(step.call(1000, { qty: 3 }, {})).to eq([900, "-100 (10%)"])
    end

    it "reports a bug in the gem's own resolvers as InvalidAmount, not as user code" do
      broken = Class.new(PriceWaterfall::Values::Path) { def call(_item, _ctx) = raise(ArgumentError, "bug") }
      step = steps::Percent.new(:p, broken.new(:item, "rate"))
      expect { step.call(100, {}, {}) }.to raise_error(PriceWaterfall::InvalidAmount, "step :p: ArgumentError: bug")
    end

    it "blames a source used as a lookup key on user code, keeping its exception as the cause" do
      step = steps::Percent.new(:p, { ctx: "rates", key: { source: "boom" } },
                                sources: { boom: ->(_item, _ctx) { raise KeyError, "nope" } })
      expect { step.call(100, {}, {}) }
        .to raise_error(an_instance_of(PriceWaterfall::StepError)
          .and(having_attributes(message: "step :p failed: KeyError: nope", cause: an_instance_of(KeyError))))
    end

    it "blames a Ruby lambda used as a lookup key on user code" do
      step = steps::Override.new(:o, { ctx: "prices", key: ->(_item, _ctx) { raise KeyError, "no sku" } })
      expect { step.call(100, {}, { prices: {} }) }
        .to raise_error(PriceWaterfall::StepError, "step :o failed: KeyError: no sku")
    end

    it "raises the original exception when a compiled condition is called outside a step" do
      condition = PriceWaterfall::Conditions::Compiler.compile(
        { source: "boom", eq: 1 }, at: "condition", sources: { boom: ->(_item, _ctx) { raise KeyError, "nope" } }
      )
      expect { condition.call({}, {}) }.to raise_error(KeyError, "nope")
    end

    it "rejects sources: that are not a Hash" do
      expect { steps::Percent.new(:p, 10, sources: [1]) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :p: sources: must be a Hash of name => callable/)
    end
  end

  describe "data conditions" do
    it "applies the discount when the condition holds" do
      expect(black_friday.call(1000, { category: "shoes" }, shopper, now: sale_day)).to eq([800, "-200 (20%)"])
    end

    it "skips when the condition does not hold" do
      expect(black_friday.call(1000, { category: "hats" }, shopper, now: sale_day))
        .to eq([1000, 'skipped (condition: item.category "hats" not in ["apparel", "shoes"])'])
    end

    it "applies when a not_in list is missing from the context" do
      step = steps::Percent.new(:promo, 10, condition: { item: "category", not_in: { ctx: "excluded" } })
      expect(step.call(1000, { category: "shoes" }, {})).to eq([900, "-100 (10%)"])
    end

    it "agrees with not/in when the list is missing" do
      step = steps::Percent.new(:promo, 10, condition: { not: { item: "category", in: { ctx: "excluded" } } })
      expect(step.call(1000, { category: "shoes" }, {})).to eq([900, "-100 (10%)"])
    end

    it "blames a Ruby lambda used as a condition operand on user code" do
      step = steps::Percent.new(:p, 10, condition: { item: "qty", gte: ->(_item, _ctx) { raise "boom" } })
      expect { step.call(100, {}, {}) }.to raise_error(PriceWaterfall::StepError, "step :p failed: RuntimeError: boom")
    end

    it "checks a between: range from the context has exactly two bounds" do
      step = steps::Percent.new(:p, 10, condition: { ctx: "total", between: { ctx: "range" } })
      expect(step.call(100, {}, { total: 25, range: [10, 20, 30] }))
        .to eq([100, "skipped (condition: ctx.total 25 can't be compared with [10, 20, 30])"])
    end

    it "accepts a Set from the context for in" do
      step = steps::Percent.new(:promo, 10, condition: { item: "category", in: { ctx: "included" } })
      expect(step.call(1000, { category: "shoes" }, { included: Set["shoes"] })).to eq([900, "-100 (10%)"])
    end

    it "names the location of an operand with an invalid encoding" do
      expect { steps::Percent.new(:promo, 10, condition: { item: "qty", gte: "1\xFF" }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :promo: condition\.gte: must be a number/)
    end

    it "writes a true fact for a skip_if: with not:" do
      step = steps::Percent.new(:promo, 10, skip_if: { not: { item: "qty", gte: 10 } })
      expect(step.call(1000, { qty: 4 }, {})).to eq([1000, "skipped (skip_if: item.qty 4 < 10)"])
    end

    it "writes true facts for an any: that failed" do
      step = steps::Percent.new(:promo, 10, condition: { any: [{ item: "qty", gte: 10 }, { ctx: "vip", eq: true }] })
      expect(step.call(1000, { qty: 4 }, { vip: false }))
        .to eq([1000, "skipped (condition: item.qty 4 < 10 and ctx.vip false != true)"])
    end

    it "explains a BasicObject value by its class" do
      step = steps::Percent.new(:p, 10, condition: { item: "o", eq: 1 })
      expect(step.call(1000, { o: BasicObject.new }, {}))
        .to eq([1000, "skipped (condition: item.o #<BasicObject> != 1)"])
    end

    it "calls a registered source once, so writing the note doesn't call it again" do
      once = CallCounter.new(0)
      step = steps::Percent.new(:p, 10, condition: { source: "once", eq: 1 }, sources: { once: })
      expect([step.call(1000, {}, {}), once.calls]).to eq([[1000, "skipped (condition: source once 0 != 1)"], 1])
    end

    it "calls a registered operator once for the same value and argument" do
      vip = CallCounter.new(false)
      step = steps::Percent.new(:vip, 5, condition: { ctx: "customer", op: "is_vip" }, operators: { is_vip: vip })
      expect([step.call(1000, {}, { customer: {} }), vip.calls])
        .to eq([[1000, "skipped (condition: ctx.customer {0 keys} is not is_vip)"], 1])
    end

    it "still skips when a Ruby callable in the condition raises while the note is written" do
      answers = [10]
      operand = ->(_item, _ctx) { answers.shift || raise("no") }
      step = steps::Percent.new(:p, 10, condition: { item: "qty", gte: operand })
      expect(step.call(1000, { qty: 4 }, {})).to eq([1000, "skipped (condition)"])
    end

    it "notes a skip without a reason when a Ruby callable gives a different answer the second time" do
      answers = [10, 1]
      step = steps::Percent.new(:p, 10, condition: { item: "qty", gte: ->(_item, _ctx) { answers.shift } })
      expect(step.call(1000, { qty: 4 }, {})).to eq([1000, "skipped (condition)"])
    end

    it "accepts a data condition for skip_if:" do
      step = steps::Percent.new(:promo, 10, skip_if: { item: "net_price", present: true })
      expect(step.call(1000, { net_price: true }, {}))
        .to eq([1000, "skipped (skip_if: item.net_price true is present)"])
    end

    it "names the step and the condition's position in errors" do
      expect { steps::Percent.new(:promo, 10, condition: { all: [{ ctx: "channel", equals: "b2b" }] }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :promo: condition\.all\[0\]: unknown key "equals"/)
    end

    it "is false rather than raising for a coupon code with an invalid encoding" do
      step = steps::Percent.new(:coupon, 10, condition: { ctx: "coupon", blank: true })
      expect(step.call(1000, {}, { coupon: "\xFF" }))
        .to eq([1000, 'skipped (condition: ctx.coupon "\xFF" is not blank)'])
    end

    it "blames a registered operator that raises on user code" do
      step = steps::Percent.new(:vip, 5, condition: { ctx: "customer", op: "is_vip" },
                                         operators: { is_vip: ->(_customer, _arg) { raise "down" } })
      failed = having_attributes(message: "step :vip failed: RuntimeError: down",
                                 cause: having_attributes(message: "down"))
      expect { step.call(1000, {}, {}) }.to raise_error(an_instance_of(PriceWaterfall::StepError).and(failed))
    end

    it "uses registered operators" do
      step = steps::Percent.new(:vip, 5, condition: { ctx: "customer", op: "is_vip" },
                                         operators: { is_vip: ->(customer, _arg) { customer[:vip] } })
      expect(step.call(1000, {}, { customer: { vip: true } })).to eq([950, "-50 (5%)"])
    end

    it "rejects operators: that are not a Hash" do
      expect { steps::Percent.new(:p, 10, operators: nil) }
        .to raise_error(PriceWaterfall::ConfigurationError, /operators: must be a Hash/)
    end
  end

  describe "time windows" do
    it "skips before the window" do
      expect(black_friday.call(1000, { category: "shoes" }, shopper, now: Time.utc(2026, 11, 1)))
        .to eq([1000, "skipped (not active: starts 2026-11-27T00:00:00Z)"])
    end

    it "skips after the window" do
      expect(black_friday.call(1000, { category: "shoes" }, shopper, now: Time.utc(2026, 12, 2)))
        .to eq([1000, "skipped (expired 2026-12-01T00:00:00Z)"])
    end

    it "rejects a String now, so request params can't move the clock" do
      expect { black_friday.call(1000, { category: "shoes" }, shopper, now: "2026-11-28T00:00:00Z") }
        .to raise_error(an_instance_of(PriceWaterfall::InvalidAmount)
          .and(having_attributes(step: :black_friday, message: /\Astep :black_friday: now must be a Time, got String/)))
    end

    it "never reads now from the context" do
      ctx = shopper.merge(now: Time.utc(2026, 11, 1), "now" => Time.utc(2026, 11, 1))
      expect(black_friday.call(1000, { category: "shoes" }, ctx, now: sale_day)).to eq([800, "-200 (20%)"])
    end

    it "checks the window before the condition" do
      expect(black_friday.call(1000, { category: "hats" }, shopper, now: Time.utc(2026, 11, 1)))
        .to eq([1000, "skipped (not active: starts 2026-11-27T00:00:00Z)"])
    end

    it "uses the clock when the call has no now" do
      step = steps::Percent.new(:promo, 10, ends_at: "2026-12-01T00:00:00Z", clock: -> { Time.utc(2027, 1, 1) })
      expect(step.call(1000, {}, {})).to eq([1000, "skipped (expired 2026-12-01T00:00:00Z)"])
    end

    it "wraps errors from the clock as user code" do
      step = steps::Percent.new(:promo, 10, ends_at: "2026-12-01T00:00:00Z", clock: -> { raise "no clock" })
      expect { step.call(1000, {}, {}) }.to raise_error(PriceWaterfall::StepError, /\Astep :promo failed: RuntimeError/)
    end

    it "rejects a clock that returns something other than a Time" do
      step = steps::Percent.new(:promo, 10, ends_at: "2026-12-01T00:00:00Z", clock: -> { 0 })
      expect { step.call(1000, {}, {}) }
        .to raise_error(PriceWaterfall::InvalidAmount, /\Astep :promo: clock must be a Time/)
    end

    it "names the step for a bad timestamp" do
      expect { steps::Percent.new(:promo, 10, starts_at: "tomorrow") }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :promo: starts_at must be a Time/)
    end

    it "rejects a time that is neither nil, a Time nor a String" do
      expect { steps::Percent.new(:promo, 10, starts_at: false) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :promo: starts_at must be a Time/)
    end

    it "checks clock: even without a window" do
      expect { steps::Percent.new(:promo, 10, clock: "bogus") }
        .to raise_error(PriceWaterfall::ConfigurationError, 'step :promo: clock must be callable, got "bogus"')
    end

    it "rejects a start date that does not exist instead of moving it" do
      expect { steps::Percent.new(:promo, 10, starts_at: "2026-02-30T00:00:00Z") }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :promo: starts_at must be .* real date/)
    end

    it "freezes the skip notes of the time window" do
      expect(black_friday.call(1000, { category: "shoes" }, shopper.merge(now: Time.utc(2026, 11, 1))).last)
        .to be_frozen
    end

    it "has no window when no time is given" do
      expect(steps::Percent.new(:promo, 10).window).to be_nil
    end

    it "keeps the window on the step" do
      expect(black_friday.window.starts_at).to eq(Time.utc(2026, 11, 27))
    end
  end

  it "rejects a time window on base" do
    expect { steps::Base.new(:base, 100, starts_at: "2026-11-27T00:00:00Z") }
      .to raise_error(PriceWaterfall::ConfigurationError,
                      /base can't take starts_at:;/)
  end
end
