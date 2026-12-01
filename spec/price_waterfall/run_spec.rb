# frozen_string_literal: true

RSpec.describe PriceWaterfall::Run do
  let(:clock) { -> { Time.utc(2026, 11, 28) } }

  # @return [String] the message of what the block raised
  def raised
    yield
  rescue RuntimeError => e
    e.message
  end

  describe ".start" do
    it "sets the run for the block and restores the previous one afterwards" do
      seen = described_class.start do |outer|
        [outer, described_class.start { described_class.current }, described_class.current]
      end
      expect([seen[0].equal?(seen[2]), seen[0].equal?(seen[1]), described_class.current]).to eq([true, false, nil])
    end

    it "restores the previous run when the block raises" do
      expect([raised { described_class.start { raise "boom" } }, described_class.current]).to eq(["boom", nil])
    end

    it "is not seen from a thread started during the run" do
      expect(described_class.start { Thread.new { described_class.current }.value }).to be_nil
    end
  end

  describe "#time" do
    it "uses the given now and never asks the clock" do
      run = described_class.new(now: Time.utc(2026, 1, 1))
      expect(run.time(clock) { raise "asked" }).to eq(Time.utc(2026, 1, 1))
    end

    it "asks each clock once per run" do
      run = described_class.new
      calls = 0
      times = Array.new(2) { run.time(clock) { calls += 1 and clock.call } }
      expect([times.uniq, calls]).to eq([[Time.utc(2026, 11, 28)], 1])
    end

    it "keeps each clock's answer apart" do
      run = described_class.new
      expect([run.time(clock) { 1 }, run.time(-> {}) { 2 }]).to eq([1, 2])
    end

    it "asks again when the clock raised" do
      run = described_class.new
      first = raised { run.time(clock) { raise "no" } }
      expect([first, run.time(clock) { 3 }]).to eq(["no", 3])
    end
  end

  describe "#remember" do
    let(:run) { described_class.new }

    it "computes once for the same callable and inputs, compared by identity" do
      item = { qty: 1 }
      results = [run.remember(clock, item, {}) { 1 }, run.remember(clock, item, {}) { 2 }]
      expect(results).to eq([1, 2]) # a new Hash literal is a different object
    end

    it "returns the kept result for the very same inputs" do
      item = {}
      ctx = {}
      expect([run.remember(clock, item, ctx) { 1 }, run.remember(clock, item, ctx) { 2 }]).to eq([1, 1])
    end

    it "keeps results for different callables apart" do
      item = {}
      expect([run.remember(:a, item) { 1 }, run.remember(:b, item) { 2 }]).to eq([1, 2])
    end

    it "keeps a nil or false result" do
      expect([run.remember(:a, 1) { nil }, run.remember(:a, 1) { raise "again" }]).to eq([nil, nil])
    end

    it "does not keep a result that raised" do
      first = raised { run.remember(:a, 1) { raise "no" } }
      expect([first, run.remember(:a, 1) { 4 }]).to eq(["no", 4])
    end
  end

  describe ".new" do
    it "rejects a String now, even a valid timestamp, so request data can't set the time" do
      expect { described_class.new(now: "2025-11-27T00:00:00Z") }
        .to raise_error(PriceWaterfall::InvalidAmount,
                        'now must be a Time, got String "2025-11-27T00:00:00Z" ' \
                        "(parse Strings yourself, e.g. Time.iso8601, so request data can't set the time)")
    end

    it "rejects a now of another type" do
      expect { described_class.new(now: 1_764_201_600) }
        .to raise_error(PriceWaterfall::InvalidAmount, /\Anow must be a Time, got Integer/)
    end

    it "accepts an object that says it is a Time" do
      zoned = Class.new(BasicObject) { def is_a?(klass) = klass == Time }.new
      expect(described_class.new(now: zoned).now).to equal(zoned)
    end
  end
end
