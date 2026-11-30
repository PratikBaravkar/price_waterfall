# frozen_string_literal: true

RSpec.describe "PriceWaterfall.define" do # rubocop:disable RSpec/DescribeClass
  let(:item) { { sku: "TEE-1", list_price_cents: 4599, qty: 4 } }
  let(:ctx) { { tier_discount: 10 } }

  let(:pricing) do
    PriceWaterfall.define do
      base { |item, _ctx| item[:list_price_cents] }
      override :price_list, ->(item, ctx) { ctx.dig(:price_list, item[:sku]) }
      percent :customer_tier, { ctx: "tier_discount" }
      tiered :volume, { 10 => 5, 50 => 10 }, quantity: { item: "qty" }
      rounding :half_up, to: 5
    end
  end

  let(:every_type) do
    PriceWaterfall.define do
      base 1000
      override(:list) { |_item, _ctx| nil }
      percent :promo, 10
      surcharge :small_order, 5
      amount :loyalty, 100
      tiered :volume, { 10 => 5 }, quantity: 20
      step(:floor) { |cents, _item, _ctx| [[cents, 800].max, "floor"] }
      rounding :floor, to: 10
    end
  end

  it "builds a frozen pipeline from the DSL, in the order the steps are written" do
    expect([pricing, pricing.names, pricing.call(item, ctx).cents])
      .to match([be_frozen, %i[base price_list customer_tier volume rounding], 4140])
  end

  it "has a method for every step type" do
    expect(every_type.steps.map(&:class).map { |klass| klass.name.split("::").last })
      .to eq(%w[Base Override Percent Surcharge Amount Tiered Custom Round])
  end

  it "keeps the caller's self in a block with an argument" do
    pct = Class.new do
      def build = PriceWaterfall.define { |p| p.base(1000) && p.percent(:promo, promo_pct) }
      def promo_pct = 25
    end
    expect(pct.new.build.call({}).cents).to eq(750)
  end

  it "keeps the caller's self in a block with any parameters" do
    klass = Class.new do
      def builds = [PriceWaterfall.define { |p, _q| p.base(price) }, PriceWaterfall.define { |*a| a[0].base(price) }]
      def price = 42
    end
    expect(klass.new.builds.map { |pricing| pricing.call({}).cents }).to eq([42, 42])
  end

  it "sets the version" do
    expect(PriceWaterfall.define(version: "2026-11-05") { base 1 }.version).to eq("2026-11-05")
  end

  describe "if: and unless:" do
    def pricing(**options) = PriceWaterfall.define { base(1000) && percent(:promo, 10, **options) }

    it "skips a step when unless: holds" do
      expect(pricing(unless: ->(item, _ctx) { item[:net_price] }).call({ net_price: true }).cents).to eq(1000)
    end

    it "runs a step only when if: holds" do
      expect(pricing(if: { item: "vip", eq: true }).call({ vip: true }).cents).to eq(900)
    end

    it "explains a data condition that skipped the step" do
      expect(pricing(if: { item: "qty", gte: 10 }).call({ qty: 4 }).entries.last.note)
        .to eq("skipped (condition: item.qty 4 < 10)")
    end

    it "rejects if: together with condition:, naming the step" do
      expect { pricing(if: true, condition: true) }
        .to raise_error(an_instance_of(PriceWaterfall::ConfigurationError)
          .and(having_attributes(message: "step :promo: use if: or condition:, not both", step: :promo)))
    end

    it "rejects unless: together with skip_if:" do
      expect { pricing(unless: true, skip_if: true) }
        .to raise_error(PriceWaterfall::ConfigurationError, "step :promo: use unless: or skip_if:, not both")
    end
  end

  describe "shared settings" do
    it "gives every step the sources" do
      pricing = PriceWaterfall.define(sources: { list: ->(item, _ctx) { item[:price] } }) do
        base({ source: "list" })
        override :contract, { source: "list" }
      end
      expect(pricing.call({ price: 700 }).cents).to eq(700)
    end

    it "gives every step the operators" do
      pricing = PriceWaterfall.define(operators: { vip: ->(customer, _arg) { customer == "vip" } }) do
        base 1000
        percent :vip, 20, if: { ctx: "customer", op: "vip" }
      end
      expect(pricing.call({}, { customer: "vip" }).cents).to eq(800)
    end

    it "adds a step's own sources to the shared ones" do
      pricing = PriceWaterfall.define(sources: { list: ->(item, _ctx) { item[:price] } }) do
        base({ source: "list" })
        amount :fee, { source: "fee" }, sources: { fee: ->(_item, _ctx) { 50 } }
      end
      expect(pricing.call({ price: 700 }).cents).to eq(650)
    end

    it "lets a step's own source replace a shared one of the same name, even written as a String" do
      pricing = PriceWaterfall.define(sources: { list: ->(_item, _ctx) { 700 } }) do
        base({ source: "list" }, sources: { "list" => ->(_item, _ctx) { 900 } })
      end
      expect(pricing.call({}).cents).to eq(900)
    end

    it "adds a step's own operators to the shared ones" do
      vip_bulk = { all: [{ ctx: "customer", op: "vip" }, { ctx: "qty", op: "bulk" }] }
      pricing = PriceWaterfall.define(operators: { vip: ->(customer, _arg) { customer == "vip" } }) do
        base(1000) && percent(:vip, 20, if: vip_bulk, operators: { bulk: ->(qty, _arg) { qty > 10 } })
      end
      expect(pricing.call({}, { customer: "vip", qty: 11 }).cents).to eq(800)
    end

    it "lets a step's own setting that is not a Hash reach the step's own check" do
      expect { PriceWaterfall.define { base(1) && percent(:promo, 10, sources: 5) } }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :promo: sources: must be a Hash/)
    end

    it "checks the shared settings even when no step uses them" do
      [{ clock: 5 }, { operators: 5 }, { sources: 5 }].each do |settings|
        expect { PriceWaterfall.define(**settings) { base 100 } }
          .to raise_error(PriceWaterfall::ConfigurationError, /\A(clock|operators|sources)/)
      end
    end

    it "keeps the shared sources and operators when a step's own are nil" do
      shared = { sources: { list: ->(_item, _ctx) { 700 } }, operators: { yes: ->(_value, _arg) { true } } }
      unset = { sources: nil, operators: nil, if: { ctx: "x", op: "yes" } }
      pricing = PriceWaterfall.define(**shared) { base({ source: "list" }, sources: nil) && percent(:p, 10, **unset) }
      expect(pricing.call({}).cents).to eq(630)
    end

    it "keeps the shared clock when a step's own clock: is nil" do
      pricing = PriceWaterfall.define(clock: -> { Time.utc(2020, 1, 1) }) do
        base 100
        percent :p, 10, starts_at: "2026-01-01T00:00:00Z", clock: nil
      end
      expect(pricing.call({}).cents).to eq(100)
    end

    it "lets a step's own clock replace the shared one" do
      pricing = PriceWaterfall.define(clock: -> { Time.utc(2020, 1, 1) }) do
        base 100
        percent :p, 10, starts_at: "2026-01-01T00:00:00Z", clock: -> { Time.utc(2026, 6, 1) }
      end
      expect(pricing.call({}).cents).to eq(90)
    end

    it "gives every time-limited step the clock, but not the base" do
      pricing = PriceWaterfall.define(clock: -> { Time.utc(2026, 12, 1) }) do
        base 1000
        percent :black_friday, 20, starts_at: "2026-11-27T00:00:00Z", ends_at: "2026-11-30T00:00:00Z"
      end
      expect(pricing.call({}).entries.last.note).to eq("skipped (expired 2026-11-30T00:00:00Z)")
    end
  end

  describe "step names" do
    it "names the base :base unless told otherwise" do
      expect(PriceWaterfall.define { base(1, name: :list_price) }.names).to eq([:list_price])
    end

    it "takes the base's name as a leading Symbol" do
      pricing = PriceWaterfall.define { base(:msrp) { |item, _ctx| item[:price] } }
      expect([pricing.names, pricing.call({ price: 5 }).cents]).to eq([[:msrp], 5])
    end

    it "takes the base's name as a leading Symbol before a value" do
      expect(PriceWaterfall.define { base :msrp, 5 }.call({}).cents).to eq(5)
    end

    it "names an extra rounding by name:" do
      pricing = PriceWaterfall.define do
        base 1001
        rounding(:floor, name: :pre_tax, to: 10) && surcharge(:tax, 10) && rounding
      end
      expect(pricing.call({}).cents).to eq(1100)
    end
  end

  context "with mistakes" do
    it "needs a block" do
      expect { PriceWaterfall.define }
        .to raise_error(PriceWaterfall::ConfigurationError, "define needs a block of steps")
    end

    it "rejects a value and a block together, naming the step" do
      expect { PriceWaterfall.define { base(1) { |_item, _ctx| 2 } } }
        .to raise_error(PriceWaterfall::ConfigurationError, "step :base: takes a value or a block, not both")
    end

    it "rejects a step without its value, naming the step" do
      %i[override percent surcharge amount].each do |method|
        expect { PriceWaterfall.define { base(1) && send(method, :promo) } }
          .to raise_error(an_instance_of(PriceWaterfall::ConfigurationError)
            .and(having_attributes(message: "step :promo: needs a value or a block", step: :promo)))
      end
    end

    it "rejects a base without its value" do
      expect { PriceWaterfall.define { base } }
        .to raise_error(PriceWaterfall::ConfigurationError, "step :base: needs a value or a block")
    end

    it "says a base name given first must be a Symbol" do
      expect { PriceWaterfall.define { base "msrp", 4599 } }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        "step :base: takes one value, got 2; a name given first must be a Symbol (base :msrp, ...)")
    end

    it "rejects more than one value" do
      expect { PriceWaterfall.define { base(1) && percent(:promo, 10, 20) } }
        .to raise_error(PriceWaterfall::ConfigurationError, "step :promo: takes one value, got 2")
    end

    it "rejects a step without a name" do
      %i[percent tiered step].each do |method|
        expect { PriceWaterfall.define { base(1) && send(method) } }
          .to raise_error(PriceWaterfall::ConfigurationError, "#{method} needs a step name first")
      end
    end

    it "rejects a bad step name before reading the rest" do
      expect { PriceWaterfall.define { base(1) && percent("", 10) } }
        .to raise_error(PriceWaterfall::ConfigurationError, 'step name must be a non-blank Symbol or String, got ""')
    end

    it "rejects the base's name given twice" do
      expect { PriceWaterfall.define { base(:msrp, 1, name: :list) } }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        "step :msrp: give the name once, as base :msrp or name: :msrp")
    end

    it "passes the base's own options to it, so it can explain them" do
      expect { PriceWaterfall.define { base(1, if: true) } }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :base: base can't take condition:/)
    end

    it "rejects an unknown keyword, naming the step" do
      expect { PriceWaterfall.define { base(1, foo: 1) } }
        .to raise_error(an_instance_of(PriceWaterfall::ConfigurationError)
          .and(having_attributes(message: /\Astep :base: unknown keyword: :foo/, step: :base)))
    end

    it "explains tiers written without braces" do
      expect { PriceWaterfall.define { base(1) && tiered(:volume, 10 => 5, quantity: 12) } }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        "step :volume: needs its tiers; write the tiers in braces, " \
                        "such as tiered :volume, { 10 => 5 }, quantity: ...")
    end

    it "explains tiers with Symbol keys written without braces" do
      expect { PriceWaterfall.define { base(1) && tiered(:volume, "10": 5, quantity: 12) } }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        /\Astep :volume: needs its tiers; write the tiers in braces/)
    end

    it "says option names are Symbols" do
      expect { PriceWaterfall.define { base(1) && percent(:p, 5, "if" => true) } }
        .to raise_error(PriceWaterfall::ConfigurationError, 'step :p: "if" can\'t be an option name; option names ' \
                                                            "are Symbols, and a Hash argument needs braces")
    end

    it "explains a value description written without braces" do
      expect { PriceWaterfall.define { base(1) && percent(:p, ctx: "pct") } }
        .to raise_error(PriceWaterfall::ConfigurationError, "step :p: needs a value or a block; write the value " \
                                                            "description in braces, such as percent :p, { ctx: ... }")
    end

    it "explains a value description with String keys written without braces" do
      expect { PriceWaterfall.define { base(1) && percent(:p, "ctx" => "pct") } }
        .to raise_error(PriceWaterfall::ConfigurationError, /such as percent :p, \{ "ctx" => \.\.\. \}\z/)
    end

    it "keeps the base's name in its braces hint" do
      expect { PriceWaterfall.define { base :msrp, source: "price" } }
        .to raise_error(PriceWaterfall::ConfigurationError, /such as base :msrp, \{ source: \.\.\. \}\z/)
    end

    it "explains a base value description written without braces" do
      expect { PriceWaterfall.define { base source: "price" } }
        .to raise_error(PriceWaterfall::ConfigurationError, "step :base: needs a value or a block; write the value " \
                                                            "description in braces, such as base({ source: ... })")
    end

    it "rejects a wrong number of arguments, naming the step" do
      expect { PriceWaterfall.define { base(1) && step(:s, ->(_c, _i, _x) {}, 2) } }
        .to raise_error(an_instance_of(PriceWaterfall::ConfigurationError)
          .and(having_attributes(message: /\Astep :s: wrong number of arguments/, step: :s)))
    end

    it "rejects a rounding mode given twice" do
      expect { PriceWaterfall.define { base(1) && rounding(:ceil, mode: :floor, to: 10) } }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        "step :rounding: give the mode once, as rounding :floor or mode: :floor")
    end

    it "rejects a nil rounding mode given with mode: too" do
      expect { PriceWaterfall.define { base(1) && rounding(nil, mode: :floor) } }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :rounding: give the mode once/)
    end

    it "takes the rounding mode as mode:" do
      expect(PriceWaterfall.define { base(105) && rounding(mode: :floor, to: 10) }.call({}).cents).to eq(100)
    end

    it "rejects a block given to tiered or rounding" do
      expect([-> { tiered(:v, { 1 => 50 }, quantity: 2) { 1 } }, -> { rounding(:floor) { 1 } }].map do |call|
        PriceWaterfall.define { base(1) && instance_exec(&call) }
      rescue PriceWaterfall::ConfigurationError => e
        e.message
      end).to eq(["step :v: tiered doesn't take a block", "step :rounding: rounding doesn't take a block"])
    end

    it "rejects more than one rounding mode" do
      expect { PriceWaterfall.define { base(1) && rounding(:floor, :ceil) } }
        .to raise_error(PriceWaterfall::ConfigurationError, "step :rounding: takes one rounding mode, got 2")
    end

    it "keeps the name :rounding for the rounding step" do
      expect { PriceWaterfall.define { base(1) && step(:rounding) { |cents, _i, _c| [cents, "x"] } } }
        .to raise_error(PriceWaterfall::ConfigurationError, /\A:rounding: the name :rounding is kept/)
    end

    it "rejects a lambda that can't take the builder as its one argument" do
      [-> {}, ->(_p, _q) {}].each do |block|
        expect { PriceWaterfall.define(&block) }
          .to raise_error(PriceWaterfall::ConfigurationError, "define's lambda must take one argument, the builder")
      end
    end

    it "rejects a block whose parameters can't take the builder positionally" do
      [proc { |k: 1| }, proc { |**o| }, proc { |&b| }, ->(**o) {}, ->(k: 1) {}].each do |block|
        expect { PriceWaterfall.define(&block) }
          .to raise_error(PriceWaterfall::ConfigurationError,
                          "define's block must take the builder as its first parameter")
      end
    end

    it "rejects a block or lambda with a required keyword" do
      [->(k:) {}, ->(*_a, k:) {}, proc { |k:| }, proc { |_p, k:| }].each do |block|
        expect { PriceWaterfall.define(&block) }
          .to raise_error(PriceWaterfall::ConfigurationError,
                          "define's block can't have required keywords; it gets the builder as its one argument")
      end
    end

    it "takes a lambda with one argument" do
      expect(PriceWaterfall.define(&->(p) { p.base 7 }).call({}).cents).to eq(7)
    end

    it "lets a step's own error through" do
      expect { PriceWaterfall.define { base(1) && percent(:promo, 150) } }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :promo: /)
    end

    it "rejects a pipeline without a base" do
      expect { PriceWaterfall.define { percent :promo, 10 } }
        .to raise_error(PriceWaterfall::ConfigurationError, "a pipeline needs a base step first")
    end

    it "rejects the unnamed rounding before the end" do
      expect { PriceWaterfall.define { base(1) && rounding && percent(:promo, 10) } }
        .to raise_error(PriceWaterfall::ConfigurationError, /\A:rounding must be the last step/)
    end
  end

  it "lists the steps added so far, without exposing its own list" do
    builder = PriceWaterfall::Builder.new
    builder.base(1)
    builder.steps.clear
    expect(builder.steps.size).to eq(1)
  end
end
