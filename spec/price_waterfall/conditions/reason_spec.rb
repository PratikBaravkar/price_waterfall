# frozen_string_literal: true

RSpec.describe PriceWaterfall::Conditions::Reason do
  def why(data, item: {}, ctx: {}, operators: {})
    PriceWaterfall::Conditions::Compiler.compile(data, at: "condition", operators:).check(item, ctx).last
  end

  describe "comparisons" do
    {
      [{ item: "qty", gte: 10 }, { qty: 4 }] => "item.qty 4 < 10",
      [{ item: "qty", gte: 10 }, { qty: 12 }] => "item.qty 12 >= 10",
      [{ item: "qty", gt: 10 }, { qty: 4 }] => "item.qty 4 <= 10",
      [{ item: "qty", lt: 10 }, { qty: 12 }] => "item.qty 12 >= 10",
      [{ item: "qty", lte: 10 }, { qty: 12 }] => "item.qty 12 > 10",
      [{ item: "qty", gte: 10 }, { qty: "12" }] => 'item.qty "12" can\'t be compared with 10',
      [{ item: "qty", gte: 10 }, {}] => "item.qty is missing",
      [{ item: "c", present: true }, {}] => "item.c is missing",
      [{ item: "qty", between: [1, 5] }, { qty: 9 }] => "item.qty 9 not between [1, 5]",
      [{ item: "qty", between: [1, 5] }, { qty: "3" }] => 'item.qty "3" can\'t be compared with [1, 5]',
      [{ item: "c", eq: "a" }, { c: "b" }] => 'item.c "b" != "a"',
      [{ item: "c", not_eq: "a" }, { c: "a" }] => 'item.c "a" == "a"',
      [{ item: "c", in: %w[a b] }, { c: "z" }] => 'item.c "z" not in ["a", "b"]',
      [{ item: "c", not_in: %w[a b] }, { c: "a" }] => 'item.c "a" in ["a", "b"]',
      [{ item: "c", present: true }, { c: " " }] => 'item.c " " is not present',
      [{ item: "c", blank: true }, { c: "x" }] => 'item.c "x" is not blank',
      [{ value: 3, eq: 4 }, {}] => "3 != 4"
    }.each do |(data, item), expected|
      it "explains #{data} with #{item} as #{expected}" do
        expect(why(data, item:)).to eq(expected)
      end
    end

    it "says a value whose == raises can't be compared, rather than claiming !=" do
      odd = Class.new { def ==(_other) = raise("no") }
      stub_const("Odd", odd)
      expect(why({ ctx: "c", eq: 1 }, ctx: { c: odd.new })).to match(/\Actx\.c #<Odd.*> can't be compared with 1\z/)
    end

    it "names a missing operand rather than blaming the value" do
      expect(why({ item: "qty", gte: { ctx: "min_qty" } }, item: { qty: 4 })).to eq("ctx.min_qty is missing")
    end

    describe "a huge number" do
      let(:huge) do
        require "bigdecimal"
        [BigDecimal("1e1000000"), 10**100_000, Rational(1, 10**100_000), Rational(3 * (10**100), 7),
         BigDecimal("-1e-1000000"), -(10**300_000), 10**50, BigDecimal("1#{"0" * 50}")]
      end

      it "is approximated from 37 digits, so every number of 36 digits is written out" do
        expect([described_class.show((10**36) - 1), described_class.show(10**36)])
          .to eq(["9" * 36, "~1.0e+36"])
      end

      it "is written approximately, the same way whatever its type, signed inside the tilde" do
        expect(huge.map { |value| described_class.show(value) })
          .to eq(["~1e1000000", "~1e100000", "~1e-100000", "~4.2857142857142854e+99",
                  "~-1e-1000000", "~-1e300000", "~1.0e+50", "~1.0e+50"])
      end

      it "is written quickly, so request data can't make a note slow" do
        values = huge
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        values.each { |value| described_class.show(value) }
        expect(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).to be < 0.1
      end
    end

    it "writes numbers parsed from Strings and Floats as decimals" do
      expect([why({ item: "qty", gte: "10" }, item: { qty: 4 }), why({ item: "qty", gte: 12.5 }, item: { qty: 4 }),
              why({ item: "qty", between: ["1.5", 3] }, item: { qty: 4 })])
        .to eq(["item.qty 4 < 10", "item.qty 4 < 12.5", "item.qty 4 not between [1.5, 3]"])
    end

    it "names both the value and the operand when both are missing" do
      expect(why({ item: "qty", gte: { ctx: "min_qty" } })).to eq("item.qty and ctx.min_qty are missing")
    end

    it "names a value once when both sides read it" do
      expect(why({ item: "a", eq: { item: "a" } })).to eq("item.a is missing")
    end

    it "shows invalid bytes the same way in a short and a long String" do
      expect([described_class.show("\xFF" * 3), described_class.show("\xFF" * 60)])
        .to eq(['"\\xFF\\xFF\\xFF"', %("#{"\\xFF" * 8}...")])
    end

    it "names both sides of an eq: that holds only because both are missing" do
      expect(why({ item: "coupon", eq: { ctx: "used" } })).to eq("item.coupon and ctx.used are missing")
    end

    it "explains a BasicObject value by its class, without calling methods on it" do
      expect(why({ ctx: "o", eq: 1 }, ctx: { o: BasicObject.new })).to eq("ctx.o #<BasicObject> != 1")
    end

    it "says a present: test that couldn't run can't be checked" do
      expect(why({ ctx: "o", present: true }, ctx: { o: BasicObject.new }))
        .to eq("ctx.o #<BasicObject> can't be checked")
    end

    it "names a missing operand of eq: even though nil can be compared" do
      expect(why({ item: "tier", eq: { ctx: "tier" } }, item: { tier: "gold" })).to eq("ctx.tier is missing")
    end

    it "names a missing bound of between: along with a missing value" do
      expect(why({ item: "qty", between: [{ ctx: "lo" }, 10] })).to eq("item.qty and ctx.lo are missing")
    end

    it "names both missing bounds of between:" do
      expect(why({ item: "q", between: [{ ctx: "lo" }, { ctx: "hi" }] }, item: { q: 4 }))
        .to eq("ctx.lo and ctx.hi are missing")
    end

    it "names a missing bound of between: instead of blaming the value" do
      expect(why({ item: "q", between: [{ ctx: "lo" }, 10] }, item: { q: 4 })).to eq("ctx.lo is missing")
    end

    it "still says a list with every bound present can't be compared" do
      expect(why({ item: "q", between: [{ ctx: "lo" }, 10] }, item: { q: "4" }, ctx: { lo: 1 }))
        .to eq('item.q "4" can\'t be compared with [1, 10]')
    end

    it "names a missing list of not_in:" do
      expect(why({ item: "c", not_in: { ctx: "blocked" } }, item: { c: "a" })).to eq("ctx.blocked is missing")
    end

    it "returns a real boolean when the value's == returns something truthy" do
      truthy = Class.new { def ==(_other) = 1 }.new
      condition = PriceWaterfall::Conditions::Compiler.compile({ ctx: "t", eq: 1 }, at: "condition")
      expect([condition.call({}, { t: truthy }), condition.check({}, { t: truthy }).first]).to eq([true, true])
    end

    it "says a value whose <=> raises can't be compared" do
      odd = Class.new(Numeric) { def <=>(_other) = raise("no") }
      expect(why({ ctx: "n", gt: 1 }, ctx: { n: odd.new })).to match(/can't be compared with 1\z/)
    end

    it "says a list from the context that isn't a list can't be compared" do
      expect(why({ item: "c", in: { ctx: "allowed" } }, item: { c: "a" }, ctx: { allowed: "a" }))
        .to eq('item.c "a" can\'t be compared with "a"')
    end

    it "names a lookup path with its key" do
      expect(why({ ctx: "prices", key: { item: "sku" }, gte: 100 }, item: { sku: "A" }, ctx: { prices: { "A" => 50 } }))
        .to eq("ctx.prices[item.sku] 50 < 100")
    end
  end

  describe "registered operators" do
    let(:operators) { { vip: ->(customer, _arg) { customer[:vip] }, over: ->(spend, limit) { spend > limit } } }

    it "explains an operator that failed" do
      expect(why({ ctx: "customer", op: "vip" }, ctx: { customer: { vip: false } }, operators:))
        .to eq("ctx.customer {1 key} is not vip")
    end

    it "says the value of an operator is missing, as comparisons do" do
      expect(why({ ctx: "customer", op: "vip" }, operators: { vip: ->(customer, _arg) { customer } }))
        .to eq("ctx.customer is missing")
    end

    it "names a missing argument, as comparisons name a missing operand" do
      over = { over: ->(spend, limit) { limit && spend > limit } }
      expect(why({ ctx: "spend", op: "over", arg: { ctx: "limit" } }, ctx: { spend: 150 }, operators: over))
        .to eq("ctx.limit is missing")
    end

    it "explains an operator that held, with its argument" do
      expect(why({ ctx: "spend", op: "over", arg: 100 }, ctx: { spend: 150 }, operators:))
        .to eq("ctx.spend 150 is over 100")
    end
  end

  describe ".show" do
    it "writes a short list in full" do
      expect(described_class.show(Set["a", "b"])).to eq('["a", "b"]')
    end

    it "cuts a long list short, counting the rest" do
      expect(described_class.show((1..5000).to_a)).to eq("[1, 2, 3, ... 4997 more]")
    end

    it "shows only the size of a Hash" do
      expect([described_class.show({}), described_class.show({ a: 1, b: 2 })]).to eq(["{0 keys}", "{2 keys}"])
    end

    it "cuts a long String short, keeping its closing quote" do
      expect(described_class.show("x" * 100)).to eq(%("#{"x" * 35}..."))
    end

    it "writes an object other than a simple value as its class, not its attributes" do
      user = Struct.new(:email).new("someone@example.com")
      stub_const("User", user.class)
      expect(described_class.show(user)).to eq("#<User>")
    end

    it "writes simple values as they are" do
      expect(%i[vip].push(7, -1.5).map { |value| described_class.show(value) }).to eq([":vip", "7", "-1.5"])
    end

    it "writes Rationals and BigDecimals as decimals, as step notes do" do
      require "bigdecimal"
      shown = [Rational(25, 2), Rational(-3, 2), Rational(1, 3), BigDecimal("4.5"), BigDecimal("NaN")]
      expect(shown.map { |value| described_class.show(value) })
        .to eq(["12.5", "-1.5", "0.3333333333333333", "4.5", "NaN"])
    end

    it "writes times in ISO-8601, as time window notes do, with milliseconds only when needed" do
      expect([described_class.show(Time.utc(2026)), described_class.show(Time.at(Rational(4, 3), in: "+05:30"))])
        .to eq(["2026-01-01T00:00:00Z", "1970-01-01T05:30:01.333+05:30"])
    end

    it "writes an object that says it is a Time, as ActiveSupport::TimeWithZone does, as a time" do
      zoned = Class.new(Struct.new(:subsec)) do
        def is_a?(klass) = klass == Time || super
        def iso8601(_digits) = "2026-11-04T10:00:00+05:30"
      end
      expect(described_class.show(zoned.new(0))).to eq("2026-11-04T10:00:00+05:30")
    end

    it "writes a list inside a list as [...], so a list containing itself can't recurse" do
      looped = [1]
      looped << looped
      expect(described_class.show(looped)).to eq("[1, [...]]")
    end

    it "joins reasons with and, counting the rest" do
      expect(described_class.join(%w[a b c d e])).to eq("a and b and c and 2 more")
    end

    it "writes a short UTF-16 String as UTF-8 text, as it does a long one" do
      expect(described_class.show("日本".encode("UTF-16LE"))).to eq('"日本"')
    end

    it "cuts a long String in an encoding that isn't ASCII-compatible" do
      expect(described_class.show(("x" * 60).encode("UTF-16LE"))).to eq(%("#{"x" * 35}..."))
    end

    it "keeps the closing quote of a cut String full of quotes" do
      shown = described_class.show('"' * 100)
      expect([shown.length <= described_class::MAX_LENGTH, shown.end_with?('..."')]).to eq([true, true])
    end

    it "keeps the closing quote of a short String that inspect makes long" do
      expect(described_class.show("\\" * 30)).to end_with('..."')
    end

    it "never calls inspect on another object" do
      expect(described_class.show(Class.new { def inspect = raise("no") }.new)).to eq("#<anonymous>")
    end

    it "writes a placeholder when a value can't be written safely" do
      expect(described_class.show(Class.new(Hash) { def size = raise("no") }.new)).to eq("#<unprintable>")
    end

    it "always shows how many more entries a long list has" do
      expect(described_class.show(%w[apparel shoes accessories bags hats]))
        .to eq('["apparel", "shoes", "accessories", ... 2 more]')
    end

    it "cuts each long entry of a list on its own" do
      expect(described_class.show(["x" * 100])).to eq(%(["#{"x" * 35}..."]))
    end

    it "cuts a long String before writing it" do
      expect(described_class.show("x" * 1_000_000).length).to eq(described_class::MAX_LENGTH)
    end

    it "names an unlabelled resolver" do
      expect(described_class.label(->(_item, _ctx) {})).to eq("value")
    end

    it "labels a callable inside a description" do
      expect(why({ item: "qty", gte: ->(_item, _ctx) { 10 } }, item: { qty: 4 })).to eq("item.qty 4 < 10")
    end
  end
end
