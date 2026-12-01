# frozen_string_literal: true

require "bigdecimal"

RSpec.describe PriceWaterfall::Number do
  describe ".parse" do
    context "with invalid input" do
      it "rejects a non-numeric String, naming what it is" do
        expect { described_class.parse("10%", "percentage") }
          .to raise_error(PriceWaterfall::InvalidAmount, 'percentage must be a number, got String "10%"')
      end

      it "rejects exponent notation" do
        expect { described_class.parse("1e1", "quantity") }.to raise_error(PriceWaterfall::InvalidAmount)
      end

      it "rejects a String with an invalid encoding" do
        expect { described_class.parse("1\xFF", "qty") }.to raise_error(PriceWaterfall::InvalidAmount, /got String/)
      end

      it "rejects an infinite Float" do
        expect { described_class.parse(Float::INFINITY, "q") }.to raise_error(PriceWaterfall::InvalidAmount, /Infinity/)
      end

      it "rejects NaN" do
        expect { described_class.parse(Float::NAN, "qty") }.to raise_error(PriceWaterfall::InvalidAmount, /NaN/)
      end

      it "rejects a non-finite BigDecimal" do
        expect { described_class.parse(BigDecimal("NaN"), "qty") }.to raise_error(PriceWaterfall::InvalidAmount)
      end

      it "rejects a huge BigDecimal" do
        expect { described_class.parse(BigDecimal("1e100000000"), "quantity") }
          .to raise_error(PriceWaterfall::InvalidAmount,
                          "quantity must have at most 1000 digits, got BigDecimal ~1e100000000")
      end

      it "rejects a huge BigDecimal quickly, before converting it", :aggregate_failures do
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        expect { described_class.parse(BigDecimal("1e100000000"), "quantity") }
          .to raise_error(PriceWaterfall::InvalidAmount)
        expect(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).to be < 0.1
      end

      it "rejects a BigDecimal with too many decimal places" do
        expect { described_class.parse(BigDecimal("1.#{"1" * 1000}"), "percentage") }
          .to raise_error(PriceWaterfall::InvalidAmount, /\Apercentage must have at most 1000 digits/)
      end

      it "rejects a tiny BigDecimal" do
        expect { described_class.parse(BigDecimal("1e-1001"), "qty") }
          .to raise_error(PriceWaterfall::InvalidAmount, /must have at most 1000 digits/)
      end

      it "rejects a numeric String that is too long, writing only its start" do
        expect { described_class.parse("1" * 1001, "quantity") }
          .to raise_error(PriceWaterfall::InvalidAmount,
                          /\Aquantity must have at most 1000 digits, got String "1+\.\.\."\z/)
      end

      it "counts every digit of a String, leading zeros included" do
        expect { described_class.parse("#{"0" * 1000}5", "q") }
          .to raise_error(PriceWaterfall::InvalidAmount, /1000 digits/)
      end

      it "doesn't count a String's spaces, sign or decimal point" do
        padded = "#{" " * 1000}+#{"1" * 999}.5 "
        expect([described_class.parse(padded, "q"), described_class.parse("+#{"1" * 1000}", "q")])
          .to eq([Rational("#{"1" * 999}.5"), Integer("1" * 1000)])
      end

      it "writes a long String that is not a number in short" do
        expect { described_class.parse("x" * 5000, "q") }
          .to raise_error(PriceWaterfall::InvalidAmount, /\Aq must be a number, got String "x+\.\.\."\z/)
      end

      it "accepts a BigDecimal and a String of 1000 digits" do
        expect([described_class.parse(BigDecimal("1e999"), "q"), described_class.parse("1" * 1000, "q")])
          .to eq([10**999, Integer("1" * 1000)])
      end

      it "counts a BigDecimal's digits as written out, on either side of the point" do
        expect([BigDecimal("1e-1000"), BigDecimal("1e1000"), BigDecimal("1e-1001")].map do |value|
          described_class.parse(value, "q")
        rescue PriceWaterfall::InvalidAmount
          :rejected
        end).to eq([Rational(1, 10**1000), :rejected, :rejected])
      end

      it "rejects a Complex number" do
        expect { described_class.parse(Complex(1, 2), "qty") }.to raise_error(PriceWaterfall::InvalidAmount, /Complex/)
      end

      it "rejects nil" do
        expect { described_class.parse(nil, "qty") }.to raise_error(PriceWaterfall::InvalidAmount, /got NilClass/)
      end
    end

    it "returns an Integer unchanged" do
      expect(described_class.parse(12, "qty")).to be_an(Integer).and eq(12)
    end

    it "returns a Rational unchanged" do
      expect(described_class.parse(Rational(1, 3), "qty")).to eq(Rational(1, 3))
    end

    it "converts a Float through its decimal form" do
      expect(described_class.parse(0.1, "qty")).to eq(Rational(1, 10))
    end

    it "converts a BigDecimal exactly" do
      expect(described_class.parse(BigDecimal("12.5"), "qty")).to eq(Rational(25, 2))
    end

    it "parses a numeric String with spaces" do
      expect(described_class.parse(" .5 ", "qty")).to eq(Rational(1, 2))
    end
  end

  describe ".format" do
    it "writes a whole number without decimals" do
      expect(described_class.format(Rational(12))).to eq("12")
    end

    it "writes an exact decimal" do
      expect(described_class.format(Rational(19, 2))).to eq("9.5")
    end

    it "writes a tiny decimal exactly" do
      expect(described_class.format(Rational(1, 10_000_000))).to eq("0.0000001")
    end

    it "writes a repeating decimal as its nearest Float" do
      expect(described_class.format(Rational(1, 3))).to eq("0.3333333333333333")
    end
  end

  describe ".format_decimal" do
    let(:values) { %w[9.9e1000000 1e1000000 1.2e300000 3.16e-2000 3.17e-2000 5e-2000].map { |text| BigDecimal(text) } }

    it "writes a huge or tiny BigDecimal as the power of ten nearest it" do
      expect(values.map { |value| described_class.format_decimal(value) })
        .to eq(%w[~1e1000001 ~1e1000000 ~1e300000 ~1e-2000 ~1e-1999 ~1e-1999])
    end

    it "writes a tiny negative Rational without failing" do
      expect(described_class.format(Rational(-1, 10**400))).to eq("~1e-400")
    end

    it "writes it as .format writes the same value as a Rational" do
      expect(values.map { |value| described_class.format(value.to_r) })
        .to eq(values.map { |value| described_class.format_decimal(value) })
    end
  end
end
