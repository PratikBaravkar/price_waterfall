# frozen_string_literal: true

require "bigdecimal"

RSpec.describe PriceWaterfall::Percentage do
  describe ".parse" do
    context "with invalid input" do
      it "rejects a negative percentage" do
        expect { described_class.parse(-5) }
          .to raise_error(PriceWaterfall::InvalidAmount, "percentage must be between 0 and 100, got -5")
      end

      it "rejects a percentage above 100" do
        expect { described_class.parse(Rational(201, 2)) }
          .to raise_error(PriceWaterfall::InvalidAmount, %r{got \(201/2\)})
      end

      it "rejects a non-numeric String" do
        expect { described_class.parse("10%") }
          .to raise_error(PriceWaterfall::InvalidAmount, 'percentage must be a number, got String "10%"')
      end

      it "rejects a String with exponent notation" do
        expect { described_class.parse("1e1") }.to raise_error(PriceWaterfall::InvalidAmount, /must be a number/)
      end

      it "rejects an infinite Float" do
        expect { described_class.parse(Float::INFINITY) }
          .to raise_error(PriceWaterfall::InvalidAmount, /got Float Infinity/)
      end

      it "rejects NaN" do
        expect { described_class.parse(Float::NAN) }.to raise_error(PriceWaterfall::InvalidAmount, /got Float NaN/)
      end

      it "rejects a non-finite BigDecimal" do
        expect { described_class.parse(BigDecimal("NaN")) }.to raise_error(PriceWaterfall::InvalidAmount, /BigDecimal/)
      end

      it "rejects a Complex number" do
        expect { described_class.parse(Complex(1, 2)) }.to raise_error(PriceWaterfall::InvalidAmount, /got Complex/)
      end

      it "rejects other objects" do
        expect { described_class.parse(:ten) }.to raise_error(PriceWaterfall::InvalidAmount, /got Symbol :ten/)
      end
    end

    it "allows any non-negative percentage with max: nil" do
      expect(described_class.parse(250, max: nil)).to eq(250)
    end

    it "still rejects a negative percentage with max: nil" do
      expect { described_class.parse(-1, max: nil) }
        .to raise_error(PriceWaterfall::InvalidAmount, "percentage must be 0 or more, got -1")
    end

    it "returns nil for nil" do
      expect(described_class.parse(nil)).to be_nil
    end

    it "keeps zero" do
      expect(described_class.parse(0)).to eq(0)
    end

    it "accepts 100" do
      expect(described_class.parse(100)).to eq(100)
    end

    it "converts an Integer to a Rational" do
      expect(described_class.parse(10)).to be_a(Rational).and eq(10)
    end

    it "keeps a Rational exact" do
      expect(described_class.parse(Rational(1, 3))).to eq(Rational(1, 3))
    end

    it "converts a Float through its decimal form, not its binary value" do
      expect(described_class.parse(0.1)).to eq(Rational(1, 10))
    end

    it "converts a BigDecimal exactly" do
      expect(described_class.parse(BigDecimal("12.5"))).to eq(Rational(25, 2))
    end

    it "parses a numeric String" do
      expect(described_class.parse("12.5")).to eq(Rational(25, 2))
    end

    it "parses a String with surrounding spaces and no leading digit" do
      expect(described_class.parse(" .5 ")).to eq(Rational(1, 2))
    end
  end

  describe ".of" do
    it "rounds the share half up to whole cents" do
      expect(described_class.of(4599, 10)).to eq(460)
    end

    it "keeps fractional percentages exact" do
      expect(described_class.of(4000, Rational(25, 2))).to eq(500)
    end
  end

  describe ".adjust" do
    it "subtracts the share by default" do
      expect(described_class.adjust(4599, Rational(10))).to eq([4139, "-460 (10%)"])
    end

    it "adds the share when increasing" do
      expect(described_class.adjust(4599, Rational(5), increase: true)).to eq([4829, "+230 (5%)"])
    end

    it "appends the suffix inside the note" do
      expect(described_class.adjust(3500, Rational(10), suffix: " at qty >= 50"))
        .to eq([3150, "-350 (10% at qty >= 50)"])
    end
  end

  describe ".format" do
    it "marks a huge inexact percentage approximate once" do
      expect(described_class.format((10**40) + Rational(1, 3))).to eq("~1.0e+40")
    end

    it "prints a whole percentage without decimals" do
      expect(described_class.format(Rational(10))).to eq("10")
    end

    it "prints a terminating decimal" do
      expect(described_class.format(Rational(25, 2))).to eq("12.5")
    end

    it "pads leading zeros in the fraction" do
      expect(described_class.format(Rational(201, 100))).to eq("2.01")
    end

    it "rounds a decimal that does not end and marks it with ~" do
      expect(described_class.format(Rational(1, 3))).to eq("~0.333333")
    end

    it "keeps a Float-derived percentage readable" do
      expect(described_class.format(described_class.parse(100 / 3.0))).to eq("~33.333333")
    end

    it "drops trailing zeros after rounding" do
      expect(described_class.format(Rational(1_000_001, 10_000_000))).to eq("~0.1")
    end
  end
end
