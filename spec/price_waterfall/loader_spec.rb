# frozen_string_literal: true

require "json"

RSpec.describe PriceWaterfall::Loader do
  def load(config, **) = PriceWaterfall.load(config, **)
  def problems(config, **) = PriceWaterfall.validate(config, **)
  def base = { "type" => "base", "value" => { "item" => "price" } }
  def steps(*entries) = { "steps" => [base, *entries] }

  def percent(name, value = 10, **rest)
    { "type" => "percent", "name" => name, "value" => value, **rest.transform_keys(&:to_s) }
  end

  describe ".load" do
    let(:every_type) do
      load(steps({ "type" => "override", "name" => "list", "value" => { "ctx" => "list" } },
                 { "type" => "surcharge", "name" => "small", "value" => "5" },
                 { "type" => "amount", "name" => "loyalty", "value" => 5000, "cap" => true },
                 { "type" => "tiered", "name" => "volume", "tiers" => { "10" => 10 },
                   "quantity" => { "item" => "qty" } },
                 { "type" => "rounding", "mode" => "floor", "to" => 10 }))
    end

    it "builds a frozen pipeline that prices like the steps it lists" do
      pricing = load(steps({ "type" => "percent", "name" => "promo", "value" => 10 }))
      expect([pricing.call({ price: 1000 }).cents, pricing.frozen?]).to eq([900, true])
    end

    it "copies the version into every result" do
      expect(load(steps.merge("version" => "2026-11-01")).call({ price: 1 }).version).to eq("2026-11-01")
    end

    it "accepts Symbol keys and Symbol types" do
      expect(load({ steps: [{ type: :base, value: 5 }] }).call({}).cents).to eq(5)
    end

    it "reads a Symbol value of a base as its value, not its name" do
      expect(problems({ steps: [{ type: "base", value: :x, name: "b" }] }))
        .to eq([{ path: "steps[0]", message: "base price must be a non-negative Integer of cents, got Symbol :x" }])
    end

    it "checks a base's name" do
      expect(problems({ steps: [{ type: "base", value: 1, name: 5 }] }).first[:message]).to start_with("name must be")
    end

    it "names a base step as given" do
      expect(load({ steps: [{ type: "base", name: "msrp", value: 5 }] }).names).to eq([:msrp])
    end

    it "builds every built-in step type from its keys" do
      expect(every_type.call({ price: 1000, qty: 10 }, { list: 2000 }).entries.map(&:note))
        .to eq(["base", "override (was 1000)", "+100 (5%)", "-2100 (fixed 5000, capped at price)",
                "skipped (10% at qty >= 10 rounds to 0)", "floor to 10"])
    end

    it "uses if, unless and time windows" do
      bulk = percent("bulk", if: { "item" => "qty", "gte" => 10 }, unless: { "ctx" => "staff", "eq" => true },
                             starts_at: "2026-11-27T00:00:00Z", ends_at: "2026-12-01T00:00:00Z")
      pricing = load(steps(bulk))
      prices = [4, 10].map { |qty| pricing.call({ price: 1000, qty: }, {}, now: Time.utc(2026, 11, 28)).cents }
      expect(prices).to eq([1000, 900])
    end

    it "names a rounding step :rounding unless given a name, with half_up as the default mode" do
      expect(load(steps({ "type" => "rounding", "name" => "pre_tax", "to" => 5 },
                        { "type" => "rounding" })).names).to eq(%i[base pre_tax rounding])
    end

    it "takes a clock for time-limited steps" do
      pricing = load(steps({ "type" => "percent", "name" => "p", "value" => 10, "ends_at" => "2026-12-01T00:00:00Z" }),
                     clock: -> { Time.utc(2027, 1, 1) })
      expect(pricing.call({ price: 1000 }).cents).to eq(1000)
    end

    it "takes hide_values" do
      expect(load(steps, hide_values: true).hide_values).to be(true)
    end

    it "raises the first problem with where it is, naming the step" do
      config = steps({ "type" => "percent", "name" => "promo", "value" => 150 })
      expect { load(config) }
        .to raise_error(an_instance_of(PriceWaterfall::ConfigurationError)
          .and(having_attributes(step: :promo, message: "steps[1]: percentage must be between 0 and 100, got 150")))
    end
  end

  describe "custom step types" do
    let(:registry) do
      PriceWaterfall::Registry.new.step(:min_margin) do |cents, item, _ctx, params|
        [[cents, item[:cost] + params[:margin]].max, "floor at cost + #{params[:margin]}"]
      end
    end

    it "runs a registered step with the entry's other keys as frozen params" do
      pricing = load(steps({ "type" => "min_margin", "margin" => 50 }), registry:)
      expect(pricing.call({ price: 100, cost: 80 }).entries.last.note).to eq("floor at cost + 50")
    end

    it "names the step after its type unless given a name" do
      expect(load(steps({ "type" => "min_margin", "margin" => 1 }, { "type" => "min_margin", "name" => "again",
                                                                     "margin" => 2 }), registry:).names)
        .to eq(%i[base min_margin again])
    end

    it "copies and freezes params, so the config can change without changing the pipeline" do
      spy = PriceWaterfall::Registry.new.step(:spy) { |cents, _item, _ctx, params| [cents, params.inspect] }
      entry = { "type" => "spy", "tags" => ["a"] }
      pricing = load(steps(entry), registry: spy)
      entry["tags"] << "b"
      expect(pricing.call({ price: 1 }).entries.last.note).to eq({ tags: ["a"] }.inspect)
    end

    it "freezes the params it passes" do
      spy = PriceWaterfall::Registry.new.step(:spy) { |c, _i, _x, params| [c, [params, params[:tags]].all?(&:frozen?).to_s] }
      expect(load(steps({ "type" => "spy", "tags" => ["a"] }),
                  registry: spy).call({ price: 1 }).entries.last.note).to eq("true")
    end

    it "reports a key with a broken encoding as unknown, rather than failing" do
      entry = { "type" => "min_margin", "\xFF" => 1 }
      expect(problems(steps(entry), registry:).first).to include(path: "steps[1]", message: start_with("unknown key"))
    end

    it "lets a registered step use conditions" do
      pricing = load(steps({ "type" => "min_margin", "margin" => 50, "if" => { "ctx" => "floor", "eq" => true } }),
                     registry:)
      expect(pricing.call({ price: 100, cost: 80 }).entries.last.skipped?).to be(true)
    end
  end

  describe ".validate" do
    it "is empty for a valid config" do
      expect(problems(steps({ "type" => "percent", "name" => "p", "value" => 10 }))).to eq([])
    end

    it "lists every problem with its path, without stopping at the first" do
      config = steps(percent("promo", if: { "all" => [{ "ctx" => "c", "equals" => 1 }] }), { "type" => "percnt" },
                     percent("p", vlaue: 2), { "type" => "percent", "name" => "x" },
                     percent("w", unless: { "item" => "q", "gte" => "x" }))
      expect(problems(config).map { |problem| problem[:path] })
        .to eq(["steps[1].if.all[0]", "steps[2].type", "steps[3]", "steps[4]", "steps[5].unless.gte"])
    end

    it "gives each problem's message without its path" do
      expect(problems(steps({ "type" => "percent", "name" => "x" })))
        .to eq([{ path: "steps[1]", message: "missing value" }])
    end

    it "names the field a value problem is in" do
      expect(problems(steps({ "type" => "tiered", "name" => "v", "tiers" => { "10" => 5 },
                              "quantity" => { "itm" => "q" } })))
        .to eq([{ path: "steps[1].quantity",
                  message: 'unknown key "itm" (expected one of: item, ctx, key, source, value)' }])
    end

    it "lists the built-in and registered step types for an unknown one" do
      registry = PriceWaterfall::Registry.new.step(:floor) { |c, _i, _x, _p| [c, ""] }
      expect(problems(steps({ "type" => "flor" }), registry:).first[:message])
        .to eq('unknown step type "flor" ' \
               "(expected one of: base, override, percent, surcharge, amount, tiered, rounding, floor)")
    end

    it "does not freeze the registry" do
      registry = PriceWaterfall::Registry.new
      problems(steps, registry:)
      expect(registry).not_to be_frozen
    end

    it "checks the config is a Hash with steps" do
      expect([problems([1]), problems({}), problems({ "steps" => [] }), problems({ "stepz" => [] })])
        .to eq([[{ path: "config", message: "must be a Hash, got [1]" }],
                [{ path: "steps", message: "missing" }],
                [{ path: "steps", message: "must be a non-empty list of steps, got []" }],
                [{ path: "config", message: 'unknown key "stepz" (expected one of: version, steps)' }]])
    end

    it "checks the version" do
      expect(problems(steps.merge("version" => 3))).to eq([{ path: "version",
                                                             message: "must be a String or nil, got 3" }])
    end

    it "checks each step is a Hash with a type" do
      expect(problems({ "steps" => [base, 1, { "name" => "x" }, { "type" => 5 }] }).map(&:values))
        .to eq([["steps[1]", "must be a Hash, got 1"], ["steps[2]", "missing type"],
                ["steps[3].type", "names must be Strings or Symbols with a valid encoding, got 5"]])
    end

    it "checks the order: a base first and only there, the rounding step last" do
      config = { "steps" => [{ "type" => "percent", "name" => "p", "value" => 1 }, base,
                             { "type" => "rounding" }, { "type" => "amount", "name" => "a", "value" => 1 }] }
      expect(problems(config).map(&:values))
        .to eq([["steps[0]", "the first step must be a base"], ["steps[1]", "only the first step can be a base"],
                ["steps[2]", "the rounding step must be last; give an earlier rounding its own name"]])
    end

    it "checks names are unique and :rounding is kept for the rounding step" do
      config = steps(percent("p"), { "type" => "amount", "name" => "p", "value" => 1 },
                     { "type" => "amount", "name" => "rounding", "value" => 1 })
      expect(problems(config).map(&:values))
        .to eq([["steps[2]", "step name :p is already used by steps[1]"],
                ["steps[3]", "the name :rounding is kept for the rounding step; give this step another name"]])
    end

    it "doesn't blame the order on a step whose type couldn't be read" do
      expect(problems({ "steps" => [{ "type" => 5 },
                                    { "type" => "percent", "name" => "p", "value" => 1 }] }).size).to eq(1)
    end

    it "checks the clock given to load" do
      expect do
        load(steps, clock: :now)
      end.to raise_error(PriceWaterfall::ConfigurationError, /\Aclock must be callable/)
    end
  end

  describe "the same rules in the DSL and as data" do
    let(:operators) { { staff: ->(email, _arg) { email.end_with?("@example.com") } } }
    let(:dsl) do
      PriceWaterfall.define(version: "v1", operators:) do
        base { |item, _ctx| item[:list] }
        override :contract, { ctx: "contracts", key: { item: "sku" } }
        percent :tier, { ctx: "tier" }, unless: { item: "net", eq: true }
        percent :black_friday, 20,
                if: { all: [{ item: "category", in: %w[apparel shoes] }, { ctx: "email", op: "staff" }] },
                starts_at: "2026-11-27T00:00:00Z", ends_at: "2026-12-01T00:00:00Z"
        tiered :volume, { 10 => 5, 50 => 10 }, quantity: { item: "qty" }
        amount :coupon, { ctx: "coupon" }
        rounding :half_up, to: 5
      end
    end
    let(:data) do
      JSON.parse(<<~JSON)
        { "version": "v1", "steps": [
          { "type": "base", "value": { "item": "list" } },
          { "type": "override", "name": "contract", "value": { "ctx": "contracts", "key": { "item": "sku" } } },
          { "type": "percent", "name": "tier", "value": { "ctx": "tier" }, "unless": { "item": "net", "eq": true } },
          { "type": "percent", "name": "black_friday", "value": 20,
            "if": { "all": [{ "item": "category", "in": ["apparel", "shoes"] }, { "ctx": "email", "op": "staff" }] },
            "starts_at": "2026-11-27T00:00:00Z", "ends_at": "2026-12-01T00:00:00Z" },
          { "type": "tiered", "name": "volume", "tiers": { "10": 5, "50": 10 }, "quantity": { "item": "qty" } },
          { "type": "amount", "name": "coupon", "value": { "ctx": "coupon" } },
          { "type": "rounding", "mode": "half_up", "to": 5 }
        ] }
      JSON
    end
    let(:loaded) { PriceWaterfall.load(data, registry: PriceWaterfall::Registry.new.operator(:staff, operators[:staff])) }
    let(:cases) do
      [[{ list: 4599, sku: "A", category: "shoes", qty: 60 }, { tier: 10, email: "pat@example.com", coupon: 100 }],
       [{ list: 4599, sku: "B", category: "hats", qty: 4, net: true },
        { contracts: { "B" => 3999 }, tier: 10, email: "x" }],
       [{ list: 999, sku: "C", category: "apparel", qty: 12 }, { tier: "12.5", email: "a@example.com" }]]
    end

    it "gives the same results, notes and skipped steps included" do
      now = Time.utc(2026, 11, 28)
      expect(cases.map { |item, ctx| loaded.call(item, ctx, now:) }).to eq(cases.map { |item, ctx|
        dsl.call(item, ctx, now:)
      })
    end
  end
end
