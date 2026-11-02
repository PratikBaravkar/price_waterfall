# frozen_string_literal: true

RSpec.describe PriceWaterfall::TimeWindow do
  let(:window) { described_class.new(starts_at: "2026-11-27T00:00:00Z", ends_at: "2026-12-01T00:00:00Z") }

  context "with an invalid configuration" do
    it "rejects a timestamp without a zone" do
      expect { described_class.new(starts_at: "2026-11-27T00:00:00") }
        .to raise_error(PriceWaterfall::ConfigurationError,
                        /\Astarts_at must be a Time or an ISO-8601 String with a zone/)
    end

    it "rejects a timestamp that does not parse" do
      expect { described_class.new(ends_at: "2026-13-45T00:00:00Z") }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Aends_at must be .* got "2026-13-45T00:00:00Z"/)
    end

    it "says a date alone is not accepted" do
      expect { described_class.new(starts_at: "2026-11-27") }
        .to raise_error(PriceWaterfall::ConfigurationError, /a date alone or a DateTime is not accepted/)
    end

    it "accepts a zone written without a colon" do
      expect(described_class.new(starts_at: "2026-11-27T00:00:00+0530").starts_at).to eq(Time.utc(2026, 11, 26, 18, 30))
    end

    it "rejects a timestamp of another type" do
      expect { described_class.new(starts_at: 20_261_127) }.to raise_error(PriceWaterfall::ConfigurationError)
    end

    it "rejects starts_at after ends_at" do
      expect { described_class.new(starts_at: "2026-12-01T00:00:00Z", ends_at: "2026-11-27T00:00:00Z") }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Astarts_at must be before ends_at/)
    end

    it "rejects starts_at equal to ends_at" do
      expect { described_class.new(starts_at: "2026-12-01T00:00:00Z", ends_at: "2026-12-01T00:00:00Z") }
        .to raise_error(PriceWaterfall::ConfigurationError, /before ends_at/)
    end

    it "rejects a clock that is not callable" do
      expect { described_class.new(starts_at: Time.now, clock: Time.now) }
        .to raise_error(PriceWaterfall::ConfigurationError, /\Aclock must be callable/)
    end

    it "rejects a clock that takes arguments" do
      expect { described_class.new(starts_at: Time.now, clock: ->(_ctx) { Time.now }) }
        .to raise_error(PriceWaterfall::ConfigurationError, /callable must take no arguments/)
    end
  end

  describe "#skip_note" do
    it "is nil inside the window" do
      expect(window.skip_note(Time.utc(2026, 11, 28))).to be_nil
    end

    it "is nil exactly at the start" do
      expect(window.skip_note(Time.utc(2026, 11, 27))).to be_nil
    end

    it "notes when the window has not started" do
      expect(window.skip_note(Time.utc(2026, 11, 1))).to eq("skipped (not active: starts 2026-11-27T00:00:00Z)")
    end

    it "notes when the window has ended, exactly at the end" do
      expect(window.skip_note(Time.utc(2026, 12, 1))).to eq("skipped (expired 2026-12-01T00:00:00Z)")
    end

    it "keeps an open end open" do
      expect(described_class.new(starts_at: "2026-11-27T00:00:00Z").skip_note(Time.utc(2030, 1, 1))).to be_nil
    end

    it "keeps an open start open" do
      expect(described_class.new(ends_at: "2026-12-01T00:00:00Z").skip_note(Time.utc(2000, 1, 1))).to be_nil
    end

    it "honours a zone offset" do
      ist = described_class.new(starts_at: "2026-11-27T00:00:00+05:30")
      expect(ist.skip_note(Time.utc(2026, 11, 26, 18, 31))).to be_nil
    end

    it "accepts a Time for the window" do
      expect(described_class.new(starts_at: Time.utc(2026, 1, 1)).skip_note(Time.utc(2025, 1, 1)))
        .to eq("skipped (not active: starts 2026-01-01T00:00:00Z)")
    end

    it "rejects a now that is not a Time" do
      expect { window.skip_note("tomorrow") }
        .to raise_error(PriceWaterfall::InvalidAmount, /\Aclock must be a Time, got String "tomorrow"/)
    end
  end

  describe "#now_from" do
    it "reads ctx[:now]" do
      expect(window.now_from({ now: Time.utc(2026, 11, 28) })).to eq(Time.utc(2026, 11, 28))
    end

    it "reads ctx[\"now\"]" do
      expect(window.now_from({ "now" => Time.utc(2026, 11, 28) })).to eq(Time.utc(2026, 11, 28))
    end

    it "falls back to ctx[\"now\"] when ctx[:now] is nil" do
      expect(window.now_from({ now: nil, "now" => Time.utc(2026, 11, 28) })).to eq(Time.utc(2026, 11, 28))
    end

    it "prefers ctx[:now] when both are set" do
      expect(window.now_from({ now: Time.utc(2026, 1, 1), "now" => Time.utc(2026, 11, 28) }))
        .to eq(Time.utc(2026, 1, 1))
    end

    it "rejects a String now, even a valid timestamp, so request data can't set the time" do
      expect { window.now_from({ "now" => "2025-11-27T00:00:00Z" }) }
        .to raise_error(PriceWaterfall::InvalidAmount,
                        'ctx now must be a Time, got String "2025-11-27T00:00:00Z" ' \
                        "(parse Strings yourself, e.g. Time.iso8601, so request data can't set the time)")
    end

    it "rejects a String now read through indifferent access" do
      params = Hash.new { |hash, key| hash[key.to_s] if key.is_a?(Symbol) }.merge("now" => "2025-11-27T00:00:00Z")
      expect { window.now_from(params) }.to raise_error(PriceWaterfall::InvalidAmount, /\Actx now must be a Time/)
    end

    it "is nil when the context has no now" do
      expect(window.now_from({})).to be_nil
    end

    it "is nil when the context is not a Hash" do
      expect(window.now_from(nil)).to be_nil
    end

    it "rejects a now of another type" do
      expect { window.now_from({ now: 1_764_201_600 }) }
        .to raise_error(PriceWaterfall::InvalidAmount, /\Actx now must be a Time, got Integer/)
    end
  end

  it "defaults the clock to the current time" do
    expect(window.clock.call).to be_within(5).of(Time.now)
  end

  it "is frozen" do
    expect(window).to be_frozen
  end
end
