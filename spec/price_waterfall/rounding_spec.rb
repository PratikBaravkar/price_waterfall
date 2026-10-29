# frozen_string_literal: true

RSpec.describe PriceWaterfall::Rounding do
  describe ".apply" do
    context "with invalid configuration" do
      it "raises on an unknown mode" do
        expect { described_class.apply(10, mode: :nearest) }
          .to raise_error(PriceWaterfall::ConfigurationError, /unknown rounding mode :nearest/)
      end

      it "raises on an unknown String mode" do
        expect { described_class.apply(10, mode: "nearest") }
          .to raise_error(PriceWaterfall::ConfigurationError, /unknown rounding mode "nearest"/)
      end

      it "raises on a mode that is neither Symbol nor String" do
        expect { described_class.apply(10, mode: nil) }.to raise_error(PriceWaterfall::ConfigurationError)
      end

      it "raises when to: is zero" do
        expect { described_class.apply(10, mode: :half_up, to: 0) }
          .to raise_error(PriceWaterfall::ConfigurationError, /positive Integer, got 0/)
      end

      it "raises when to: is negative" do
        expect { described_class.apply(10, mode: :half_up, to: -5) }
          .to raise_error(PriceWaterfall::ConfigurationError, /positive Integer/)
      end

      it "raises when to: is not an Integer" do
        expect { described_class.apply(10, mode: :half_up, to: 2.5) }
          .to raise_error(PriceWaterfall::ConfigurationError, /positive Integer, got 2.5/)
      end
    end

    context "with an invalid amount" do
      it "raises on a Float, even one that looks like whole cents" do
        expect { described_class.apply(1.005 * 100, mode: :half_up) }
          .to raise_error(PriceWaterfall::InvalidAmount, /got Float 100.49999/)
      end

      it "raises on a numeric String" do
        expect { described_class.apply("12.5", mode: :half_up) }
          .to raise_error(PriceWaterfall::InvalidAmount, /got String "12.5"/)
      end

      it "raises on a non-numeric String" do
        expect { described_class.apply("abc", mode: :half_up) }.to raise_error(PriceWaterfall::InvalidAmount)
      end

      it "raises on nil" do
        expect { described_class.apply(nil, mode: :half_up) }
          .to raise_error(PriceWaterfall::InvalidAmount, /got NilClass nil/)
      end

      it "raises on a BigDecimal" do
        require "bigdecimal"
        expect { described_class.apply(BigDecimal("12.5"), mode: :half_up) }
          .to raise_error(PriceWaterfall::InvalidAmount, /got BigDecimal/)
      end
    end

    context "with exact halves" do
      it "rounds -2.5 away from zero with half_up" do
        expect(described_class.apply(Rational(-5, 2), mode: :half_up)).to eq(-3)
      end

      it "rounds 2.5 up with half_up" do
        expect(described_class.apply(Rational(5, 2), mode: :half_up)).to eq(3)
      end

      it "rounds 2.5 to the even neighbour with bankers" do
        expect(described_class.apply(Rational(5, 2), mode: :bankers)).to eq(2)
      end

      it "rounds 3.5 to the even neighbour with bankers" do
        expect(described_class.apply(Rational(7, 2), mode: :bankers)).to eq(4)
      end
    end

    context "with directional modes" do
      it "rounds towards positive infinity with ceiling" do
        expect(described_class.apply(Rational(21, 10), mode: :ceiling)).to eq(3)
      end

      it "rounds a negative value towards positive infinity with ceiling" do
        expect(described_class.apply(Rational(-21, 10), mode: :ceiling)).to eq(-2)
      end

      it "rounds towards negative infinity with floor" do
        expect(described_class.apply(Rational(29, 10), mode: :floor)).to eq(2)
      end

      it "rounds a negative value towards negative infinity with floor" do
        expect(described_class.apply(Rational(-21, 10), mode: :floor)).to eq(-3)
      end

      it "no longer accepts the ambiguous :up name" do
        expect { described_class.apply(1, mode: :up) }.to raise_error(PriceWaterfall::ConfigurationError)
      end
    end

    context "when rounding to a multiple" do
      it "rounds to the nearest 5" do
        expect(described_class.apply(4139, mode: :half_up, to: 5)).to eq(4140)
      end

      it "rounds a half-way value to the nearest 10 with half_up" do
        expect(described_class.apply(4125, mode: :half_up, to: 10)).to eq(4130)
      end

      it "rounds a half-way value to the even multiple of 10 with bankers" do
        expect(described_class.apply(4125, mode: :bankers, to: 10)).to eq(4120)
      end

      it "rounds up to the next multiple of 10 with ceiling" do
        expect(described_class.apply(4121, mode: :ceiling, to: 10)).to eq(4130)
      end

      it "rounds down to the previous multiple of 10 with floor" do
        expect(described_class.apply(4129, mode: :floor, to: 10)).to eq(4120)
      end
    end

    it "accepts a String mode, as read from JSON or YAML" do
      expect(described_class.apply(4139, mode: "half_up", to: 5)).to eq(4140)
    end

    it "returns an Integer for Rational input" do
      expect(described_class.apply(Rational(4599, 10), mode: :half_up)).to be_an(Integer).and eq(460)
    end

    it "leaves an exact multiple unchanged" do
      expect(described_class.apply(4140, mode: :ceiling, to: 5)).to eq(4140)
    end
  end

  describe ".validate!" do
    it "returns the mode as a Symbol" do
      expect(described_class.validate!("half_up", 5)).to eq(:half_up)
    end
  end

  describe ".rounder" do
    it "rejects a bad configuration up front" do
      expect { described_class.rounder(:nearest) }.to raise_error(PriceWaterfall::ConfigurationError)
    end

    it "rejects a Float amount" do
      expect { described_class.rounder(:half_up).call(1.5) }.to raise_error(PriceWaterfall::InvalidAmount, /got Float/)
    end

    it "rounds with the configuration it was built with" do
      expect(described_class.rounder("half_up", to: 5).call(4139)).to eq(4140)
    end

    it "keeps the normalized mode and to:" do
      expect(described_class.rounder("floor", to: 10)).to have_attributes(mode: :floor, to: 10)
    end

    it "is frozen, so it can be shared" do
      expect(described_class.rounder(:half_up)).to be_frozen
    end
  end

  describe PriceWaterfall::Rounding::Rounder do
    it "validates when built directly" do
      expect { described_class.new(mode: :half_up, to: 0) }
        .to raise_error(PriceWaterfall::ConfigurationError, /positive Integer, got 0/)
    end

    it "normalizes a String mode when built directly" do
      expect(described_class.new(mode: "half_up").mode).to eq(:half_up)
    end

    it "validates changes made with #with" do
      expect { described_class.new(mode: :floor).with(to: 0) }.to raise_error(PriceWaterfall::ConfigurationError)
    end

    it "applies changes made with #with" do
      expect(described_class.new(mode: :floor).with(mode: "ceiling")).to have_attributes(mode: :ceiling, to: 1)
    end
  end

  describe ".round" do
    it "is private, since it skips validation" do
      expect { described_class.round(1, "half_up", 1) }.to raise_error(NoMethodError, /private method/)
    end
  end

  describe ".normalize_mode" do
    it "returns the Symbol for a String name" do
      expect(described_class.normalize_mode("bankers")).to eq(:bankers)
    end

    it "returns a known Symbol unchanged" do
      expect(described_class.normalize_mode(:ceiling)).to eq(:ceiling)
    end

    it "returns nil for an unknown name" do
      expect(described_class.normalize_mode("nearest")).to be_nil
    end
  end
end
