# frozen_string_literal: true

RSpec.describe PriceWaterfall::Entry do
  let(:entry) { described_class.new(step: :customer_tier, before: 4599, after: 4139, note: "-460 (10%)") }

  it "keeps the step, prices and note" do
    expect([entry.step, entry.before, entry.after, entry.note]).to eq([:customer_tier, 4599, 4139, "-460 (10%)"])
  end

  it "gives the change as after - before" do
    expect(entry.delta).to eq(-460)
  end

  it "gives a positive delta for a surcharge" do
    expect(entry.with(after: 4829).delta).to eq(230)
  end

  it "turns a String step name into a Symbol" do
    expect(described_class.new(step: "base", before: 0, after: 1, note: "base").step).to eq(:base)
  end

  it "maps to_h with a block, like Hash#to_h" do
    expect(entry.to_h { |key, value| [key.to_s, value] }).to include("delta" => -460)
  end

  it "includes the delta in to_h" do
    expect(entry.to_h)
      .to eq({ step: :customer_tier, before: 4599, after: 4139, delta: -460, note: "-460 (10%)", skipped: false })
  end

  it "is frozen, with a frozen note" do
    note = +"base"
    expect(described_class.new(step: :base, before: 0, after: 1, note:)).to be_frozen.and(
      have_attributes(note: be_frozen)
    )
  end

  it "does not freeze the caller's note" do
    note = +"base"
    described_class.new(step: :base, before: 0, after: 1, note:)
    expect(note).not_to be_frozen
  end

  it "can be built again from to_h" do
    expect(described_class.new(**entry.to_h)).to eq(entry)
  end

  it "rejects a delta that doesn't match" do
    expect { described_class.new(**entry.to_h, delta: 0) }
      .to raise_error(PriceWaterfall::InvalidAmount, "entry :customer_tier delta 0 doesn't match after - before (-460)")
  end

  it "rejects a delta that is not an Integer, even when it is equal" do
    expect { described_class.new(**entry.to_h, delta: -460.0) }
      .to raise_error(PriceWaterfall::InvalidAmount, "entry :customer_tier delta must be an Integer, got -460.0")
  end

  it "says a String delta must be an Integer" do
    expect { described_class.new(**entry.to_h, delta: "1") }
      .to raise_error(PriceWaterfall::InvalidAmount, 'entry :customer_tier delta must be an Integer, got "1"')
  end

  it "keeps a binary step name and a broken note as UTF-8, so to_h can be stored as JSON" do
    require "json"
    stored = described_class.new(step: "caf\xC3\xA9".b, before: 0, after: 1, note: "a\xFF")
    expect(JSON.parse(JSON.generate(stored.to_h))).to include("step" => "café", "note" => "a\uFFFD")
  end

  it "converts a note in another encoding to UTF-8" do
    expect(described_class.new(step: :a, before: 0, after: 1, note: "é".encode("ISO-8859-1")).note.encoding)
      .to eq(Encoding::UTF_8)
  end

  it "is read back from to_h with String keys" do
    expect(described_class.from_h(entry.to_h.transform_keys(&:to_s))).to eq(entry)
  end

  it "compares by value" do
    expect(entry).to eq(entry.with(note: "-460 (10%)"))
  end

  context "with invalid values" do
    it "rejects a price that is not whole cents" do
      expect { described_class.new(step: :a, before: 0, after: 45.99, note: "") }
        .to raise_error(PriceWaterfall::InvalidAmount, /\Aentry after must be a non-negative Integer of cents/)
    end

    it "rejects a negative price" do
      expect { described_class.new(step: :a, before: -1, after: 0, note: "") }
        .to raise_error(PriceWaterfall::InvalidAmount, /\Aentry before must be/)
    end

    it "rejects a blank step" do
      expect { described_class.new(step: " ", before: 0, after: 0, note: "") }
        .to raise_error(PriceWaterfall::InvalidAmount, 'entry step must be a non-blank Symbol or String, got " "')
    end

    it "rejects a step that is only Unicode whitespace" do
      expect { described_class.new(step: "\u00A0", before: 0, after: 0, note: "") }
        .to raise_error(PriceWaterfall::InvalidAmount, /\Aentry step must be a non-blank/)
    end

    it "doesn't write the class of a price that shows its size" do
      expect { described_class.new(step: :a, before: { a: 1, b: 2 }, after: 0, note: "") }
        .to raise_error(PriceWaterfall::InvalidAmount, /got \{2 keys\}\z/)
    end

    it "doesn't write the class of a price twice" do
      expect { described_class.new(step: :a, before: Object.new, after: 0, note: "") }
        .to raise_error(PriceWaterfall::InvalidAmount, /got #<Object>\z/)
    end

    it "rejects a step name with a line break, which would break explain" do
      expect { described_class.new(step: "a\nb", before: 0, after: 0, note: "") }
        .to raise_error(PriceWaterfall::InvalidAmount, /\Aentry step must not contain control characters/)
    end

    it "rejects changing delta, which is worked out" do
      expect { entry.with(delta: 5) }
        .to raise_error(PriceWaterfall::InvalidAmount,
                        "entry can't change delta; change step, before, after, note or skipped")
    end

    it "rejects a step name with an invalid encoding, as steps do" do
      expect { described_class.new(step: "a\xFF", before: 0, after: 0, note: "") }
        .to raise_error(PriceWaterfall::InvalidAmount, /\Aentry step must be text that converts to UTF-8/)
    end

    it "writes the class of a Set price, which reads like a list" do
      expect { described_class.new(step: :a, before: Set[1, 2], after: 0, note: "") }
        .to raise_error(PriceWaterfall::InvalidAmount, /got Set \[1, 2\]\z/)
    end

    it "converts a step name in an encoding that isn't ASCII-compatible" do
      expect(described_class.new(step: "ab".encode("UTF-16LE"), before: 0, after: 0, note: "").step).to eq(:ab)
    end

    it "checks a step name after converting it, so a control character can't get in as bytes" do
      expect { described_class.new(step: "a\xC2\x85b".b, before: 0, after: 0, note: "") }
        .to raise_error(PriceWaterfall::InvalidAmount, /\Aentry step must not contain control characters/)
    end

    it "rejects a step of another type" do
      expect { described_class.new(step: 1, before: 0, after: 0, note: "") }
        .to raise_error(PriceWaterfall::InvalidAmount, /got 1\z/)
    end

    it "rejects a note that is not a String" do
      expect { described_class.new(step: :a, before: 0, after: 0, note: nil) }
        .to raise_error(PriceWaterfall::InvalidAmount, "entry note must be a String, got nil")
    end

    it "validates with too" do
      expect { entry.with(after: -5) }.to raise_error(PriceWaterfall::InvalidAmount)
    end
  end

  describe "skipped" do
    let(:skipped) do
      described_class.new(step: :volume, before: 4139, after: 4139, note: "skipped (x)", skipped: true)
    end

    it "is false unless given" do
      expect(entry.skipped?).to be(false)
    end

    it "is kept, and compared" do
      expect([skipped.skipped?, skipped == skipped.with(skipped: false)]).to eq([true, false])
    end

    it "is read back from to_h" do
      expect(described_class.from_h(JSON.parse(JSON.generate(skipped.to_h)))).to eq(skipped)
    end

    it "is false for a stored entry without it" do
      expect(described_class.from_h({ step: "base", before: 0, after: 5, note: "base" }).skipped?).to be(false)
    end

    it "must be true or false" do
      expect { entry.with(skipped: "yes") }
        .to raise_error(PriceWaterfall::InvalidAmount, 'entry :customer_tier skipped must be true or false, got "yes"')
    end

    it "can't be true for a step that changed the price" do
      expect { entry.with(skipped: true) }
        .to raise_error(PriceWaterfall::InvalidAmount, "entry :customer_tier is skipped but changed the price by -460")
    end

    it "names the stored entry that is wrong" do
      stored = { entries: [{ step: "base", before: 0, after: 5, note: "base", skipped: true }] }
      expect { PriceWaterfall::Result.from_h(stored) }
        .to raise_error(PriceWaterfall::InvalidAmount, /\Aresult\.entries\[0\]: entry :base is skipped but changed/)
    end
  end
end
