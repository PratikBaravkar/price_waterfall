# frozen_string_literal: true

RSpec.describe PriceWaterfall::Keys do
  describe ".read" do
    it "rejects an unknown key, naming where and what is allowed" do
      expect { described_class.read({ "vlaue" => 1 }, %i[item ctx], "steps[0]") }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        'steps[0]: unknown key "vlaue" (expected one of: item, ctx)')
    end

    it "rejects a key given as both String and Symbol" do
      expect { described_class.read({ "item" => "a", item: "b" }, %i[item], "value") }
        .to raise_error(PriceWaterfall::ConfigurationError, 'value: key "item" is given twice')
    end

    it "rejects a key that is not a String or Symbol" do
      expect { described_class.read({ 1 => "a" }, %i[item], "value") }
        .to raise_error(PriceWaterfall::ConfigurationError, "value: keys must be Strings or Symbols, got 1")
    end

    it "reads String keys as Symbols" do
      expect(described_class.read({ "ctx" => "tier" }, %i[item ctx], "value")).to eq({ ctx: "tier" })
    end

    it "keeps Symbol keys" do
      expect(described_class.read({ item: "qty" }, %i[item ctx], "value")).to eq({ item: "qty" })
    end
  end
end
