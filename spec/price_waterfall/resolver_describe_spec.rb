# frozen_string_literal: true

RSpec.describe PriceWaterfall::Resolver do
  describe ".build with a description" do
    it "builds a path for item:" do
      expect(described_class.build({ "item" => "qty" }).call({ qty: 3 }, {})).to eq(3)
    end

    it "builds a path with a lookup key" do
      price = described_class.build({ ctx: "price_list", key: { item: "sku" } })
      expect(price.call({ sku: "A" }, { price_list: { "A" => 4000 } })).to eq(4000)
    end

    it "builds a registered source" do
      expect(described_class.build({ source: "fixed" }, sources: { fixed: ->(_i, _c) { 7 } }).call({}, {})).to eq(7)
    end

    it "rejects a description with no item, ctx, source or value" do
      expect { described_class.build({ key: "a" }) }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        /\Avalue: needs exactly one of item, ctx, source or value, got none\z/)
    end

    it "rejects a description with two roots" do
      expect { described_class.build({ item: "a", ctx: "b" }) }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        /needs exactly one of item, ctx, source or value, got item, ctx\z/)
    end

    it "allows key: lookups nested #{PriceWaterfall::Resolver::MAX_DEPTH} levels deep" do
      deep = (1..PriceWaterfall::Resolver::MAX_DEPTH).reduce({ item: "sku" }) { |inner, _| { ctx: "map", key: inner } }
      expect(described_class.build(deep).call({ sku: "A" }, { map: { "A" => "A" } })).to eq("A")
    end

    it "rejects deeper key: nesting as a configuration error instead of exhausting the stack" do
      deep = (1..20_000).reduce({ item: "sku" }) { |inner, _| { ctx: "map", key: inner } }
      expect { described_class.build(deep) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Avalue(\.key){33}: key: lookups nest more than 32/)
    end

    it "rejects a key: that refers to itself" do
      cyclic = { ctx: "map" }
      cyclic[:key] = cyclic
      expect { described_class.build(cyclic) }.to raise_error(PriceWaterfall::ConfigurationError, /nest more than 32/)
    end

    it "takes a Hash literally under value:" do
      expect(described_class.build({ "value" => { min: 1, max: 5 } }).call({}, {})).to eq({ min: 1, max: 5 })
    end

    it "rejects key: with value:" do
      expect { described_class.build({ value: { "A" => 1 }, key: "A" }) }
        .to raise_error(PriceWaterfall::ConfigurationError, "value: key only works with item or ctx")
    end

    it "rejects key: with source:" do
      expect { described_class.build({ source: "a", key: "b" }, sources: { a: ->(_i, _c) {} }) }
        .to raise_error(PriceWaterfall::ConfigurationError, "value: key only works with item or ctx")
    end

    it "rejects an unknown key, naming where" do
      expect { described_class.build({ itme: "qty" }, at: "quantity") }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Aquantity: unknown key "itme"/)
    end

    it "names a nested key description in errors" do
      expect { described_class.build({ ctx: "list", key: { bad: 1 } }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Avalue\.key: unknown key "bad"/)
    end
  end
end
