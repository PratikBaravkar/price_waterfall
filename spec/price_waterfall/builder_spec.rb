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

    it "rejects if: together with condition:" do
      expect { pricing(if: true, condition: true) }
        .to raise_error(PriceWaterfall::ConfigurationError, "use if: or condition:, not both")
    end

    it "rejects unless: together with skip_if:" do
      expect { pricing(unless: true, skip_if: true) }
        .to raise_error(PriceWaterfall::ConfigurationError, "use unless: or skip_if:, not both")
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
