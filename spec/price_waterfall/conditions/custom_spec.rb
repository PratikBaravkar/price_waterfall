# frozen_string_literal: true

RSpec.describe PriceWaterfall::Conditions::Custom do
  let(:value) { PriceWaterfall::Resolver.build({ ctx: "customer" }) }
  let(:no_arg) { PriceWaterfall::Values::Literal.new(nil) }
  let(:operators) { { is_vip: ->(customer, _arg) { customer[:lifetime_spend_cents] > 1_000_000 } } }

  def custom(name, operators = self.operators, arg: no_arg) = described_class.new(value, name, arg, operators, at: "if")

  it "rejects an unknown operator" do
    expect { custom("is_gold") }
      .to raise_error(PriceWaterfall::ConfigurationError, 'if: unknown operator "is_gold" (registered: is_vip)')
  end

  it "rejects a name that is not a String or Symbol" do
    expect { custom(1) }.to raise_error(PriceWaterfall::ConfigurationError, "if: op must be a name, got 1")
  end

  it "rejects a registered value that is not callable" do
    expect { custom(:vip, { vip: true }) }
      .to raise_error(PriceWaterfall::ConfigurationError, 'if: operator "vip" is not callable, got true')
  end

  it "says a nil registration is not callable rather than unknown" do
    expect { custom(:vip, { vip: nil }) }
      .to raise_error(PriceWaterfall::ConfigurationError, 'if: operator "vip" is not callable, got nil')
  end

  it "rejects a name registered as both a String and a Symbol" do
    expect { custom(:vip, { "vip" => ->(_v, _a) {}, vip: ->(_v, _a) {} }) }
      .to raise_error(PriceWaterfall::ConfigurationError, 'if: operators: "vip" is registered more than once')
  end

  it "rejects a callable that does not take (value, arg)" do
    expect { custom(:vip, { vip: ->(value) { value } }) }
      .to raise_error(PriceWaterfall::ConfigurationError, /\Aif: operator "vip": callable must take \(value, arg\)/)
  end

  it "is true when the operator returns a truthy value" do
    expect(custom("is_vip").call({}, { customer: { lifetime_spend_cents: 2_000_000 } })).to be(true)
  end

  it "is false when the operator returns a falsy value" do
    expect(custom(:is_vip).call({}, { customer: { lifetime_spend_cents: 10 } })).to be(false)
  end

  it "passes the resolved argument" do
    over = custom(:over, { "over" => ->(customer, cents) { customer[:spend] > cents } },
                  arg: PriceWaterfall::Resolver.build({ ctx: "threshold" }))
    expect(over.call({}, { customer: { spend: 50 }, threshold: 40 })).to be(true)
  end

  it "keeps the registered name as a Symbol" do
    expect(custom("is_vip").name).to eq(:is_vip)
  end
end
