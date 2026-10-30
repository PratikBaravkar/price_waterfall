# frozen_string_literal: true

RSpec.describe "Steps with data inputs" do # rubocop:disable RSpec/DescribeClass
  def steps = PriceWaterfall::Steps

  let(:black_friday) do
    steps::Percent.new(:black_friday, 20,
                       condition: { "all" => [{ "item" => "category", "in" => %w[apparel shoes] },
                                              { "ctx" => "customer.group", "not_eq" => "staff" }] },
                       starts_at: "2026-11-27T00:00:00Z", ends_at: "2026-12-01T00:00:00Z")
  end
  let(:shopper) { { customer: { group: "retail" }, now: Time.utc(2026, 11, 28) } }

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

    it "rejects sources: that are not a Hash" do
      expect { steps::Percent.new(:p, 10, sources: [1]) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :p: sources: must be a Hash of name => callable/)
    end
  end

  describe "data conditions" do
    it "applies the discount when the condition holds" do
      expect(black_friday.call(1000, { category: "shoes" }, shopper)).to eq([800, "-200 (20%)"])
    end

    it "skips when the condition does not hold" do
      expect(black_friday.call(1000, { category: "hats" }, shopper)).to eq([1000, "skipped (condition)"])
    end

    it "accepts a data condition for skip_if:" do
      step = steps::Percent.new(:promo, 10, skip_if: { item: "net_price", present: true })
      expect(step.call(1000, { net_price: true }, {})).to eq([1000, "skipped (condition)"])
    end

    it "names the step and the condition's position in errors" do
      expect { steps::Percent.new(:promo, 10, condition: { all: [{ ctx: "channel", equals: "b2b" }] }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Astep :promo: condition\.all\[0\]: unknown key "equals"/)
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
      expect(black_friday.call(1000, { category: "shoes" }, shopper.merge(now: Time.utc(2026, 11, 1))))
        .to eq([1000, "skipped (not active: starts 2026-11-27T00:00:00Z)"])
    end

    it "skips after the window" do
      expect(black_friday.call(1000, { category: "shoes" }, shopper.merge(now: "2026-12-02T00:00:00Z")))
        .to eq([1000, "skipped (expired 2026-12-01T00:00:00Z)"])
    end

    it "checks the window before the condition" do
      expect(black_friday.call(1000, { category: "hats" }, shopper.merge(now: Time.utc(2026, 11, 1))))
        .to eq([1000, "skipped (not active: starts 2026-11-27T00:00:00Z)"])
    end

    it "uses the clock when the context has no now" do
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
                      /base can't take condition:, skip_if:, starts_at: or ends_at:/)
  end
end
