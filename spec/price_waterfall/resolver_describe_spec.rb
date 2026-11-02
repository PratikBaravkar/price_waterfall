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
        .to raise_error(PriceWaterfall::ConfigurationError, /\Avalue: needs exactly one of item, ctx, source or value/)
    end

    it "rejects a description with two roots" do
      expect { described_class.build({ item: "a", ctx: "b" }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /needs exactly one of item, ctx, source or value/)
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
