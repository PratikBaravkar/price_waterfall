# frozen_string_literal: true

RSpec.describe PriceWaterfall::Conditions::Comparison do
  def check(operator, value, operand)
    described_class.new(PriceWaterfall::Values::Literal.new(value), operator, PriceWaterfall::Values::Literal.new(operand))
                   .call({}, {})
  end

  {
    [:eq, "wholesale", "wholesale"] => true, [:eq, "10", 10] => false, [:eq, 10, 10.0] => true,
    [:not_eq, "staff", "retail"] => true, [:not_eq, "staff", "staff"] => false,
    [:in, "shoes", %w[apparel shoes]] => true, [:in, "hats", %w[apparel shoes]] => false,
    [:in, "shoes", "shoes"] => false, [:in, "shoes", Set["shoes"]] => true, [:in, "shoes", nil] => false,
    [:not_in, "shoes", Set["shoes"]] => false, [:not_in, "shoes", nil] => true, [:not_in, nil, nil] => true,
    [:not_in, "hats", %w[apparel shoes]] => true, [:not_in, "shoes", %w[apparel shoes]] => false,
    [:not_in, "shoes", "hats"] => false,
    [:gt, 11, 10] => true, [:gt, 10, 10] => false, [:gte, 10, 10] => true, [:gte, 9, 10] => false,
    [:lt, 9, 10] => true, [:lt, 10, 10] => false, [:lte, 10, 10] => true, [:lte, 11, 10] => false,
    [:gt, nil, 10] => false, [:gte, 10, nil] => false, [:lt, "a", 5] => false, [:lte, Rational(1, 2), 0.5] => true,
    [:gt, "9", "10"] => false, [:lt, "10", "9"] => false, [:gte, "12", 10] => false, [:gt, 1, Complex(0, 1)] => false,
    [:gt, Time.utc(2026, 2), Time.utc(2026, 1)] => true, [:lt, Time.utc(2026, 1), 5] => false,
    [:between, "b", %w[a c]] => false, [:gt, Float::NAN, 1] => false,
    [:between, 10_000, [10_000, 50_000]] => true, [:between, 50_000, [10_000, 50_000]] => true,
    [:between, 9_999, [10_000, 50_000]] => false, [:between, 50_001, [10_000, 50_000]] => false,
    [:between, nil, [1, 2]] => false, [:between, 5, [1, nil]] => false,
    [:between, 25, [10, 20, 30]] => false, [:between, 15, [10]] => false, [:between, 15, 10..20] => false,
    [:lte, nil, 1] => false,
    [:present, "SAVE10", true] => true, [:present, "  ", true] => false, [:present, nil, true] => false,
    [:present, [], true] => false, [:present, false, true] => false, [:present, 0, true] => true,
    [:blank, nil, true] => true, [:blank, "", true] => true, [:blank, {}, true] => true, [:blank, "x", true] => false,
    [:present, "\xFF", true] => true, [:blank, "\xFF".b.force_encoding("UTF-8")[0, 0], true] => true
  }.each do |(operator, value, operand), expected|
    it "is #{expected} for #{value.inspect} #{operator} #{operand.inspect}" do
      expect(check(operator, value, operand)).to be(expected)
    end
  end

  it "is false for a value whose == raises" do
    odd = Class.new { def ==(_other) = raise("no") }.new
    expect(check(:eq, odd, 1)).to be(false)
  end

  it "is false for present: on a value whose empty? raises" do
    odd = Class.new { def empty? = raise("no") }.new
    expect(check(:present, odd, true)).to be(false)
  end

  it "still raises errors from reading the value" do
    comparison = described_class.new(PriceWaterfall::Resolver.build({ ctx: "a" }), :eq,
                                     PriceWaterfall::Values::Literal.new(1))
    expect { comparison.call({}, Struct.new(:a).new(1)) }
      .to raise_error(PriceWaterfall::InvalidAmount, /\Actx must be a Hash/)
  end

  it "resolves the value and operand with the item and context" do
    comparison = described_class.new(PriceWaterfall::Resolver.build({ item: "qty" }), :gte,
                                     PriceWaterfall::Resolver.build({ ctx: "min_qty" }))
    expect(comparison.call({ qty: 12 }, { min_qty: 10 })).to be(true)
  end

  it "lists every operator" do
    expect(described_class::OPERATORS).to eq(%i[eq not_eq in not_in gt gte lt lte between present blank])
  end

  it "is frozen" do
    expect(described_class.new(PriceWaterfall::Values::Literal.new(1), :eq, PriceWaterfall::Values::Literal.new(1)))
      .to be_frozen
  end
end
