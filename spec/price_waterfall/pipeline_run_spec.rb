# frozen_string_literal: true

# One Pipeline#call is one run: one moment, user code called once, one way of writing reasons.
RSpec.describe PriceWaterfall::Pipeline do
  def steps = PriceWaterfall::Steps
  def midnight = Time.utc(2026, 12, 1)

  describe "#call with time windows" do
    let(:clock) do
      times = [midnight - 1, midnight]
      -> { times.shift || midnight }
    end
    let(:bundle) do
      PriceWaterfall.define(clock:) do
        base 1000
        percent :shirt_promo, 10, ends_at: "2026-12-01T00:00:00Z"
        percent :hat_promo, 10, ends_at: "2026-12-01T00:00:00Z"
      end
    end

    it "asks the clock once, so steps that end together agree on which side of the end it is" do
      expect(bundle.call({}).entries.drop(1).map(&:note)).to eq(["-100 (10%)", "-90 (10%)"])
    end

    it "prices at the now: given, without asking the clock" do
      expect(bundle.call({}, {}, now: midnight).entries.drop(1).map(&:note))
        .to eq(["skipped (expired 2026-12-01T00:00:00Z)"] * 2)
    end

    it "rejects a now: that is not a Time" do
      expect { bundle.call({}, {}, now: "2026-11-30T00:00:00Z") }
        .to raise_error(PriceWaterfall::InvalidAmount, /\Anow must be a Time, got String/)
    end

    it "gives a step called from inside the run the run's moment" do
      inner = steps::Percent.new(:inner, 10, ends_at: "2026-12-01T00:00:00Z")
      nested = steps::Custom.new(:nested) { |cents, item, ctx| inner.call(cents, item, ctx) }
      expect(described_class.new([steps::Base.new(:base, 1000), nested]).call({}, {}, now: midnight).cents).to eq(1000)
    end
  end

  describe "#call with a registered source" do
    let(:tier) { CallCounter.new(10) }

    it "calls it once in a step, for both the decision and the skipped step's note" do
      pricing = PriceWaterfall.define(sources: { tier: }) do
        base 1000
        percent :big_spender, { source: "tier" }, if: { source: "tier", gt: 50 }
      end
      expect([pricing.call({}).entries.last.note, tier.calls]).to eq(["skipped (condition: source tier 10 <= 50)", 1])
    end

    context "when a step changes the context it reads" do
      let(:pricing) do
        PriceWaterfall.define(sources: { tier: ->(_item, ctx) { ctx[:tier] } }) do
          base 1000
          percent :first, { source: "tier" }
          step(:upgrade) { |cents, _item, ctx| [cents, "tier #{ctx[:tier] = 20}"] }
          percent :second, { source: "tier" }
        end
      end

      it "reads it again in a later step, which sees the change" do
        expect(pricing.call({}, { tier: 10 }).entries.last.note).to eq("-180 (20%)")
      end
    end
  end

  describe "hide_values:" do
    def rules
      proc do
        base 1000
        percent :volume, 10, if: { item: "qty", gte: { ctx: "min_qty" } }
        percent :vip, 5, if: { ctx: "customer.email", op: "staff", arg: "example.com" }
        percent :window, 5, if: { item: "qty", between: [{ ctx: "low" }, 9] }
        percent :code, 5, if: { ctx: "code", eq: "BF26" }
      end
    end

    def notes(hide_values:, item: { qty: 4 })
      ctx = { min_qty: 10, customer: { email: "pat@example.org" }, low: 5, code: "XMAS" }
      operators = { staff: ->(email, domain) { email.end_with?("@#{domain}") } }
      PriceWaterfall.define(hide_values:, operators:, &rules).call(item, ctx).entries.drop(1).map(&:note)
    end

    it "writes what each condition read, without the values, keeping values written in the rules" do
      expect(notes(hide_values: true))
        .to eq(["skipped (condition: item.qty < ctx.min_qty)",
                'skipped (condition: ctx.customer.email is not staff "example.com")',
                "skipped (condition: item.qty not between [ctx.low, 9])",
                'skipped (condition: ctx.code != "BF26")'])
    end

    it "shows the values by default" do
      expect(notes(hide_values: false).first).to eq("skipped (condition: item.qty 4 < 10)")
    end

    it "names what couldn't be compared without its value" do
      expect(notes(hide_values: true, item: { qty: "12" }).first)
        .to eq("skipped (condition: item.qty can't be compared with ctx.min_qty)")
    end

    it "carries over to a step called with its own now: from inside the pipeline" do
      inner = steps::Percent.new(:inner, 10, condition: { item: "qty", gte: 10 })
      nested = steps::Custom.new(:nested) { |cents, item, ctx| inner.call(cents, item, ctx, now: midnight) }
      pricing = described_class.new([steps::Base.new(:base, 1000), nested], hide_values: true)
      expect(pricing.call({ qty: 4 }).entries.last.note).to eq("skipped (condition: item.qty < 10)")
    end

    it "is copied from the definition" do
      expect(PriceWaterfall.define(hide_values: true) { base 1 }.hide_values).to be(true)
    end

    it "must be true or false" do
      expect { described_class.new([steps::Base.new(:base, 1)], hide_values: "yes") }
        .to raise_error(PriceWaterfall::ConfigurationError, 'hide_values: must be true or false, got "yes"')
    end
  end

  describe "#call recording skipped steps" do
    let(:pricing) do
      PriceWaterfall.define do
        base { |item, _ctx| item[:price] }
        override :contract, { ctx: "contract" }
        percent :promo, 10, if: { item: "qty", gte: 10 }
        percent :member, 10, unless: ->(_item, ctx) { ctx[:guest] }
        percent :sale, 10, ends_at: "2026-11-27T00:00:00Z"
        amount :coupon, { ctx: "coupon" }
        tiered :volume, { 50 => 5 }, quantity: { item: "qty" }
        surcharge :tiny, 1
        step(:custom) { |cents, _item, _ctx| [cents, "unchanged"] }
        rounding :half_up, to: 1
      end
    end

    def skipped(item, ctx, now: Time.utc(2026, 11, 28))
      pricing.call(item, ctx, now:).entries.select(&:skipped?).map(&:step)
    end

    it "marks every step that didn't apply, whatever its note says" do
      expect(skipped({ price: 40, qty: 4 }, { guest: true }))
        .to eq(%i[contract promo member sale coupon volume tiny])
    end

    it "leaves steps that applied, and custom steps, unmarked" do
      expect(skipped({ price: 4000, qty: 60 }, { contract: 5000, coupon: 100 }, now: Time.utc(2026, 11, 1)))
        .to eq([])
    end
  end
end
