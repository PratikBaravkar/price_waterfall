# frozen_string_literal: true

RSpec.describe PriceWaterfall::Registry do
  subject(:registry) { described_class.new }

  def config_error(message) = raise_error(PriceWaterfall::ConfigurationError, message)

  it "keeps each kind by Symbol name, String names included" do
    registry.step("floor") { |cents, _item, _ctx, _params| [cents, "x"] }
    registry.source(:tier) { |_item, _ctx| 1 }
    registry.operator("vip") { |_value, _arg| true }
    expect([registry.steps.keys, registry.sources.keys, registry.operators.keys]).to eq([[:floor], [:tier], [:vip]])
  end

  it "takes a callable instead of a block, and returns itself for chaining" do
    tier = ->(_item, _ctx) { 1 }
    expect(registry.source(:tier, tier).sources).to eq({ tier: tier })
  end

  it "gives frozen copies of what it holds" do
    registry.source(:tier) { |_item, _ctx| 1 }
    expect(registry.sources).to be_frozen.and(eq(registry.sources))
  end

  it "rejects a step type that is built in" do
    expect { registry.step(:percent) { |c, _i, _x, _p| [c, ""] } }.to config_error("step :percent is built in")
  end

  it "rejects an operator named like a built-in test" do
    expect { registry.operator("eq") { |_v, _a| true } }.to config_error("operator :eq is built in")
  end

  it "rejects a name registered twice, as a String and a Symbol" do
    registry.source(:tier) { |_i, _c| 1 }
    expect { registry.source("tier") { |_i, _c| 2 } }.to config_error("source :tier is already registered")
  end

  it "rejects a name that is not a String or Symbol" do
    expect { registry.source(1) { |_i, _c| 1 } }.to config_error(/\Asources: names must be Strings or Symbols/)
  end

  it "needs a callable or a block" do
    expect { registry.source(:tier) }.to config_error("source :tier: needs a callable or a block, got nil")
  end

  it "takes a callable or a block, not both" do
    expect { registry.source(:tier, ->(_i, _c) { 1 }) { |_i, _c| 2 } }
      .to config_error("source :tier: takes a callable or a block, not both")
  end

  it "checks a custom step takes (cents, item, ctx, params)" do
    expect { registry.step(:floor, ->(cents) { [cents, ""] }) }
      .to config_error(/\Astep :floor: .*\(cents, item, ctx, params\)/)
  end

  it "checks an operator takes (value, arg)" do
    expect { registry.operator(:vip, ->(value) { value }) }.to config_error(/\Aoperator :vip: .*\(value, arg\)/)
  end

  it "can't be changed once frozen" do
    registry.freeze
    expect { registry.source(:tier) { |_i, _c| 1 } }.to config_error("source :tier: the registry is frozen")
  end

  it "is frozen by a pipeline built from it" do
    PriceWaterfall.load({ steps: [{ type: "base", value: 1 }] }, registry:)
    expect([registry, registry.steps]).to all(be_frozen)
  end

  it "is not shared between instances" do
    registry.source(:tier) { |_i, _c| 1 }
    expect(described_class.new.sources).to be_empty
  end

  it "gives define its sources and operators, frozen" do
    registry.source(:tier) { |_item, _ctx| 10 }.operator(:big) { |value, _arg| value > 5 }
    pricing = PriceWaterfall.define(registry:) do
      base(1000) && percent(:p, { source: "tier" }, if: { source: "tier", op: "big" })
    end
    expect([pricing.call({}).cents, registry.frozen?]).to eq([900, true])
  end

  describe "copies" do
    it "has tables of its own, so adding to a copy leaves the original as it was" do
      copy = registry.dup.source(:tier) { |_i, _c| 1 }
      expect([registry.sources, copy.sources.keys]).to eq([{}, [:tier]])
    end

    it "can be added to when copied from a frozen registry" do
      expect(registry.freeze.dup.source(:tier) { |_i, _c| 1 }.sources.keys).to eq([:tier])
    end
  end

  it "rejects a step type no step could be named after" do
    expect { registry.step("") { |c, _i, _x, _p| [c, ""] } }.to config_error(/\Astep name must be a non-blank/)
  end

  describe "as define's registry:" do
    before { registry.source(:vip) { |_item, _ctx| 1 } }

    it "lets sources: replace a registered source, by String or Symbol name" do
      prices = [:vip, "vip"].map do |name|
        pricing = PriceWaterfall.define(registry:, sources: { name => ->(_i, _c) { 50 } }) { base({ source: "vip" }) }
        pricing.call({}).cents
      end
      expect(prices).to eq([50, 50])
    end

    it "reports bad sources: as a ConfigurationError" do
      expect { PriceWaterfall.define(registry:, sources: nil) { base 1 } }.to config_error(/\Asources: must be a Hash/)
    end
  end

  describe "registry: given something else" do
    def message
      yield
    rescue PriceWaterfall::ConfigurationError => e
      e.message
    end

    it "is rejected by define, load and validate alike" do
      messages = [message { PriceWaterfall.define(registry: {}) { base 1 } },
                  message { PriceWaterfall.load({}, registry: {}) },
                  message { PriceWaterfall.validate({}, registry: {}) }]
      expect(messages).to all(eq("registry: must be a PriceWaterfall::Registry, got {0 keys}"))
    end
  end
end
