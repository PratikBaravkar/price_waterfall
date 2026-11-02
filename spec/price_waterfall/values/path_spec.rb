# frozen_string_literal: true

RSpec.describe PriceWaterfall::Values::Path do
  def path(root, dotted, key: nil) = described_class.new(root, dotted, key:)

  context "with an invalid path" do
    it "rejects an empty segment" do
      expect { path(:ctx, "customer..group") }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Avalue: ctx path must be a dotted String/)
    end

    it "rejects a segment with spaces around it, which could never match" do
      expect { path(:item, "qty ") }
        .to raise_error(PriceWaterfall::ConfigurationError, /spaces around them, got "qty "/)
    end

    it "rejects a blank path" do
      expect { path(:item, " ") }.to raise_error(PriceWaterfall::ConfigurationError, /got " "/)
    end

    it "rejects a path that is not a String or Symbol" do
      expect { path(:item, 1) }.to raise_error(PriceWaterfall::ConfigurationError, /got 1/)
    end

    it "names where the description is" do
      expect { described_class.new(:item, "", at: "condition.all[0]") }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Acondition\.all\[0\]: item path/)
    end
  end

  it "reads from the item" do
    expect(path(:item, "qty").call({ qty: 4 }, { qty: 9 })).to eq(4)
  end

  it "reads from the context" do
    expect(path(:ctx, "qty").call({ qty: 4 }, { qty: 9 })).to eq(9)
  end

  it "digs into a dotted path" do
    expect(path(:ctx, "customer.group").call({}, { customer: { group: "staff" } })).to eq("staff")
  end

  it "accepts a Symbol path" do
    expect(path(:item, :qty).call({ qty: 4 }, {})).to eq(4)
  end

  it "reads String keys" do
    expect(path(:ctx, "customer.group").call({}, { "customer" => { "group" => "staff" } })).to eq("staff")
  end

  it "tries the Symbol key before the String key" do
    expect(path(:item, "qty").call({ qty: 1, "qty" => 2 }, {})).to eq(1)
  end

  it "gives nil for a missing key" do
    expect(path(:ctx, "customer.group").call({}, { customer: {} })).to be_nil
  end

  it "gives nil when something along the path is not a Hash" do
    expect(path(:ctx, "customer.group").call({}, { customer: "acme" })).to be_nil
  end

  it "ignores a Hash's default value" do
    expect(path(:ctx, "tier").call({}, Hash.new(0))).to be_nil
  end

  it "never runs a Hash's default proc" do
    ran = false
    path(:ctx, "tier").call({}, Hash.new { ran = true })
    expect(ran).to be(false)
  end

  it "gives nil when the context is nil" do
    expect(path(:ctx, "tier").call({}, nil)).to be_nil
  end

  it "raises when the context is not a Hash, which is a caller mistake" do
    expect { path(:ctx, "customer.tier").call({}, Struct.new(:customer).new({})) }
      .to raise_error(PriceWaterfall::InvalidAmount,
                      /\Actx must be a Hash to read "customer\.tier", got .* \(pass a Hash, e\.g\. params\.to_h/)
  end

  it "raises when the item is not a Hash" do
    expect { path(:item, "qty").call([1], {}) }.to raise_error(PriceWaterfall::InvalidAmount, /\Aitem must be a Hash/)
  end

  it "rejects a path with an invalid encoding" do
    expect { path(:item, "q\xFF") }.to raise_error(PriceWaterfall::ConfigurationError, /path must be a dotted String/)
  end

  context "with a lookup key" do
    let(:price_list) { path(:ctx, "price_list", key: PriceWaterfall::Resolver.build({ item: "sku" })) }

    it "looks up by a key read from the item" do
      expect(price_list.call({ sku: "TEE-1" }, { price_list: { "TEE-1" => 4000 } })).to eq(4000)
    end

    it "tries a String key as a Symbol too" do
      expect(price_list.call({ sku: "TEE1" }, { price_list: { TEE1: 4000 } })).to eq(4000)
    end

    it "tries a Symbol key as a String too" do
      expect(price_list.call({ sku: :TEE1 }, { price_list: { "TEE1" => 4000 } })).to eq(4000)
    end

    it "finds nothing for a key with an invalid encoding instead of raising" do
      expect(price_list.call({ sku: "\xFF" }, { price_list: { TEE1: 4000 } })).to be_nil
    end

    it "finds a key with an invalid encoding stored as it is" do
      expect(price_list.call({ sku: "\xFF" }, { price_list: { "\xFF" => 1 } })).to eq(1)
    end

    it "tries an Integer key as a String and a Symbol too" do
      rates = path(:ctx, "rates", key: PriceWaterfall::Resolver.build({ item: "sku" }))
      expect([rates.call({ sku: 5 }, { rates: { "5": 400 } }), rates.call({ sku: 5 }, { rates: { "5" => 300 } })])
        .to eq([400, 300])
    end

    it "looks up any other key only as it is" do
      expect(path(:ctx, "rates", key: PriceWaterfall::Values::Literal.new(1.5)).call({}, { rates: { 1.5 => 2 } }))
        .to eq(2)
    end

    it "looks up a literal key" do
      expect(path(:ctx, "rates", key: PriceWaterfall::Values::Literal.new(10)).call({}, { rates: { 10 => 3 } }))
        .to eq(3)
    end

    it "finds nothing when the key resolves to nil, even with a blank entry" do
      expect(price_list.call({}, { price_list: { "" => 5, nil => 6 } })).to be_nil
    end

    it "ignores the default value of the looked-up Hash" do
      expect(price_list.call({ sku: "NOPE" }, { price_list: Hash.new(0) })).to be_nil
    end

    it "gives nil when the key is missing" do
      expect(price_list.call({ sku: "NOPE" }, { price_list: { "TEE-1" => 4000 } })).to be_nil
    end
  end

  it "is frozen" do
    expect(path(:item, "qty")).to be_frozen
  end
end
