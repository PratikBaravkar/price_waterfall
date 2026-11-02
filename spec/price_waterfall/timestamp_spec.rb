# frozen_string_literal: true

RSpec.describe PriceWaterfall::Timestamp do
  describe ".parse" do
    it "parses a zoned ISO-8601 String" do
      expect(described_class.parse("2026-11-27T00:00:00Z")).to eq(Time.utc(2026, 11, 27))
    end

    it "keeps the date in the String's own zone" do
      expect(described_class.parse("2026-11-27T00:00:00+05:30")).to eq(Time.utc(2026, 11, 26, 18, 30))
    end

    it "returns a Time unchanged" do
      time = Time.utc(2026, 1, 1)
      expect(described_class.parse(time)).to equal(time)
    end

    it "accepts February 29 in a leap year" do
      expect(described_class.parse("2028-02-29T00:00:00Z")).to eq(Time.utc(2028, 2, 29))
    end

    it "rejects a day that does not exist instead of moving it to the next month" do
      expect { described_class.parse("2026-02-30T00:00:00Z") }.to raise_error(ArgumentError, "no such date")
    end

    it "rejects an hour of 24, which would move the date" do
      expect { described_class.parse("2026-11-27T24:00:00Z") }.to raise_error(ArgumentError)
    end

    it "accepts an hour-only offset" do
      expect(described_class.parse("2026-11-27T05:00:00+05")).to eq(Time.utc(2026, 11, 27))
    end

    it "rejects a date alone, though its day looks like an offset" do
      expect { described_class.parse("2026-11-27") }.to raise_error(ArgumentError, "not a timestamp")
    end

    it "rejects a String without a zone" do
      expect { described_class.parse("2026-11-27T00:00:00") }.to raise_error(ArgumentError, "not a timestamp")
    end

    it "rejects a String with an invalid encoding" do
      expect { described_class.parse("2026-11-27T00:00:00\xFFZ") }.to raise_error(ArgumentError)
    end
  end

  describe ".date_like?" do
    it "is true for a String starting with a date" do
      expect(described_class.date_like?("2026-11-27T00:00:00")).to be(true)
    end

    it "is false for a number" do
      expect(described_class.date_like?("2026")).to be(false)
    end

    it "is false for something other than a String" do
      expect(described_class.date_like?(Time.now)).to be(false)
    end
  end
end
