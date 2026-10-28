# frozen_string_literal: true

RSpec.describe PriceWaterfall::Rounding do
  describe ".apply" do
    context "with invalid configuration" do
      it "raises on an unknown mode" do
        expect { described_class.apply(10, mode: :nearest) }
          .to raise_error(PriceWaterfall::ConfigurationError, /unknown rounding mode :nearest/)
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

    context "with exact halves" do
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
      it "rounds up towards positive infinity" do
        expect(described_class.apply(Rational(21, 10), mode: :up)).to eq(3)
      end

      it "rounds down towards negative infinity" do
        expect(described_class.apply(Rational(29, 10), mode: :down)).to eq(2)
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

      it "rounds up to the next multiple of 10" do
        expect(described_class.apply(4121, mode: :up, to: 10)).to eq(4130)
      end

      it "rounds down to the previous multiple of 10" do
        expect(described_class.apply(4129, mode: :down, to: 10)).to eq(4120)
      end
    end

    it "returns an Integer for Rational input" do
      expect(described_class.apply(Rational(4599, 10), mode: :half_up)).to be_an(Integer).and eq(460)
    end

    it "leaves an exact multiple unchanged" do
      expect(described_class.apply(4140, mode: :up, to: 5)).to eq(4140)
    end
  end
end
