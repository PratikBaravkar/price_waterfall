# frozen_string_literal: true

RSpec.describe PriceWaterfall::Result do
  def entry(step, before, after, note) = PriceWaterfall::Entry.new(step:, before:, after:, note:)

  let(:entries) do
    [entry(:base, 0, 4599, "base"), entry(:price_list, 4599, 4599, "no override"),
     entry(:customer_tier, 4599, 4139, "-460 (10%)"), entry(:volume, 4139, 4139, "skipped (qty 4 below 10)"),
     entry(:rounding, 4139, 4140, "half_up to 5")]
  end
  let(:result) { described_class.new(entries:, version: "2026-11-01") }

  it "gives the last entry's price as the final price" do
    expect(result.cents).to eq(4140)
  end

  it "gives 0 when there are no entries" do
    expect(described_class.new(entries: []).cents).to eq(0)
  end

  it "keeps the version" do
    expect(result.version).to eq("2026-11-01")
  end

  it "keeps the version in UTF-8, so to_h can be written as JSON" do
    expect(described_class.new(entries:, version: "v\xFF".b).version).to eq("v\uFFFD")
  end

  it "has no version unless given one" do
    expect(described_class.new(entries:).version).to be_nil
  end

  describe "#explain" do
    let(:explained) do
      <<~TEXT.chomp
        base               4599  base
        price_list         4599  no override
        customer_tier      4139  -460 (10%)
        volume             4139  skipped (qty 4 below 10)
        rounding           4140  half_up to 5
      TEXT
    end

    it "writes one line per step, names aligned and prices right-aligned" do
      expect(result.explain).to eq(explained)
    end

    it "keeps each step on one line, escaping line breaks in a note" do
      broken = described_class.new(entries: [entry(:base, 0, 1, "line one\nline two\r")])
      expect(broken.explain).to eq('base         1  line one\nline two\r')
    end

    it "escapes every control character, so a note can't send terminal codes" do
      coloured = described_class.new(entries: [entry(:base, 0, 1, "a\tb\e[31m")])
      expect(coloured.explain).to eq('base         1  a\tb\e[31m')
    end

    it "writes notes and names in mixed encodings as UTF-8 without raising" do
      latin = entry(:base, 0, 1, "é".encode("ISO-8859-1"))
      binary = entry("rabais_été", 1, 1, "\xFF".b)
      expect(described_class.new(entries: [latin, binary]).explain.lines.map(&:strip))
        .to eq(["base               1  é", "rabais_été         1  \uFFFD"])
    end

    it "escapes bidirectional controls and separators, which could reorder or break a line" do
      expect(described_class.new(entries: [entry(:base, 0, 1, "a\u202Eb\u2028c\u2029d\u2066e\u061C")]).explain)
        .to end_with('a\u202Eb\u2028c\u2029d\u2066e\u061C')
    end

    it "escapes zero-width characters, so two names can't look the same" do
      expect(described_class.new(entries: [entry("v\u200Bip", 0, 1, "a\u2060b\uFEFF")]).explain)
        .to eq('v\u200Bip         1  a\u2060b\uFEFF')
    end

    it "escapes tag characters, which could hide text, writing them unambiguously" do
      expect(described_class.new(entries: [entry(:base, 0, 1, "ok\u{E0041}\u{E007F}")]).explain)
        .to end_with('ok\u{E0041}\u{E007F}')
    end

    it "escapes other invisible format characters, such as interlinear annotations" do
      expect(described_class.new(entries: [entry(:base, 0, 1, "a\uFFF9b\u2061c\u206A")]).explain)
        .to end_with('a\uFFF9b\u2061c\u206A')
    end

    it "keeps zero-width joiners and soft hyphens, which emoji and Indic scripts need" do
      text = "\u{1F468}\u200D\u{1F469} \u0915\u094D\u200C\u0937 co\u00ADop"
      expect(described_class.new(entries: [entry(:base, 0, 1, text)]).explain).to end_with(text)
    end

    it "writes a note in an encoding Ruby can't convert, keeping its ASCII" do
      expect(described_class.new(entries: [entry(:base, 0, 1, (+"ab\xFF").force_encoding("UTF-7"))]).explain)
        .to end_with("ab\uFFFD")
    end

    it "keeps backslashes, so a value a reason wrote with inspect isn't escaped twice" do
      note = 'skipped (condition: item.name "5\" screen" != "x")'
      expect(described_class.new(entries: [entry(:base, 0, 1, note)]).explain).to end_with(note)
    end

    it "escapes format characters in a step name" do
      expect(described_class.new(entries: [entry("a\u202Eb", 0, 1, "x")]).explain).to start_with('a\u202Eb')
    end

    it "keeps non-ASCII text in a note" do
      expect(described_class.new(entries: [entry(:base, 0, 1, "réduction")]).explain).to end_with("réduction")
    end

    it "writes a note with a broken encoding without raising" do
      expect(described_class.new(entries: [entry(:base, 0, 1, "a\xFF")]).explain).to end_with("a\uFFFD")
    end

    it "writes a note in an ASCII-incompatible encoding as UTF-8" do
      expect(described_class.new(entries: [entry(:base, 0, 1, "ab".encode("UTF-16LE"))]).explain).to end_with("ab")
    end

    it "is empty without entries" do
      expect(described_class.new(entries: []).explain).to eq("")
    end

    it "is also the String form" do
      expect(result.to_s).to eq(result.explain)
    end
  end

  describe "#to_h" do
    it "gives the price, version and every entry, ready to store" do
      expect(result.to_h).to include(cents: 4140, version: "2026-11-01")
        .and include(entries: include({ step: :customer_tier, before: 4599, after: 4139, delta: -460,
                                        note: "-460 (10%)", skipped: false }))
    end

    it "maps with a block, like Hash#to_h" do
      expect(result.to_h { |key, value| [key.to_s, value] }.keys).to eq(%w[cents version entries])
    end

    it "round-trips through JSON" do
      require "json"
      expect(JSON.parse(JSON.generate(result.to_h))["entries"].first)
        .to eq({ "step" => "base", "before" => 0, "after" => 4599, "delta" => 4599, "note" => "base",
                 "skipped" => false })
    end
  end

  it "is frozen, with frozen entries and version" do
    version = +"v1"
    expect(described_class.new(entries:, version:)).to be_frozen
      .and(have_attributes(entries: be_frozen, version: be_frozen))
  end

  it "does not freeze the caller's Array or version" do
    list = entries.dup
    version = +"v1"
    described_class.new(entries: list, version:)
    expect([list.frozen?, version.frozen?]).to eq([false, false])
  end

  it "compares by value" do
    expect(result).to eq(described_class.new(entries: entries.dup, version: "2026-11-01"))
  end

  context "with invalid values" do
    it "rejects entries that do not follow on from each other" do
      expect { described_class.new(entries: [entry(:base, 0, 100, "base"), entry(:promo, 90, 80, "-10")]) }
        .to raise_error(PriceWaterfall::InvalidAmount, "entry :promo starts at 90, but :base ended at 100")
    end

    it "rejects entries that are not Entry objects" do
      expect { described_class.new(entries: [{ step: :base }]) }
        .to raise_error(PriceWaterfall::InvalidAmount, /\Aentries must be an Array of PriceWaterfall::Entry/)
    end

    it "rejects entries that are not an Array" do
      expect { described_class.new(entries: nil) }.to raise_error(PriceWaterfall::InvalidAmount)
    end

    it "rejects a version that is not a String" do
      expect { described_class.new(entries:, version: 7) }
        .to raise_error(PriceWaterfall::ConfigurationError, "version must be a String or nil, got 7")
    end

    it "validates with too" do
      expect { result.with(version: :v2) }.to raise_error(PriceWaterfall::ConfigurationError)
    end
  end

  describe ".from_h" do
    it "reads back what to_h wrote" do
      expect(described_class.from_h(result.to_h)).to eq(result)
    end

    it "reads back a result stored as JSON, with String keys" do
      require "json"
      expect(described_class.from_h(JSON.parse(JSON.generate(result.to_h)))).to eq(result)
    end

    it "accepts a result without cents or version" do
      expect(described_class.from_h({ entries: [entries.first.to_h] }).cents).to eq(4599)
    end

    it "catches cents that don't match the entries" do
      expect { described_class.from_h(result.to_h.merge(cents: 1)) }
        .to raise_error(PriceWaterfall::InvalidAmount, "result cents 1 doesn't match its entries (4140)")
    end

    it "catches a changed entry, by its delta" do
      changed = result.to_h
      changed[:entries][2] = changed[:entries][2].merge(delta: -10)
      expect { described_class.from_h(changed) }
        .to raise_error(PriceWaterfall::InvalidAmount,
                        "result.entries[2]: entry :customer_tier delta -10 doesn't match after - before (-460)")
    end

    it "names an entry with a missing key" do
      expect { described_class.from_h({ entries: [{ step: "base", before: 0, after: 1 }] }) }
        .to raise_error(PriceWaterfall::InvalidAmount, "result.entries[0]: missing note")
    end

    it "rejects an unknown key" do
      expect { described_class.from_h({ entries: [], total: 1 }) }
        .to raise_error(PriceWaterfall::InvalidAmount, /\Aresult: unknown key "total"/)
    end

    it "rejects entries that are not an Array, without writing out what they hold" do
      expect { described_class.from_h({ entries: { email: "a@b.c" } }) }
        .to raise_error(PriceWaterfall::InvalidAmount, "result: entries must be an Array, got {1 key}")
    end

    it "rejects a bad version as InvalidAmount, like every other bad stored value" do
      expect { described_class.from_h({ entries: [], version: 20_261_101 }) }
        .to raise_error(PriceWaterfall::InvalidAmount, "result: version must be a String or nil, got 20261101")
    end

    it "shortens an unknown key" do
      expect { described_class.from_h({ entries: [], "k" * 200 => 1 }) }
        .to raise_error(PriceWaterfall::InvalidAmount, /unknown key "k+\.\.\." \(expected/)
    end

    it "doesn't write out a Hash used as a key" do
      expect { described_class.from_h({ entries: [], { email: "a@b.c" } => 1 }) }
        .to raise_error(PriceWaterfall::InvalidAmount, "result: keys must be Strings or Symbols, got {1 key}")
    end

    it "names the entry with a bad value" do
      changed = result.to_h
      changed[:entries][3] = changed[:entries][3].merge(after: -1)
      expect { described_class.from_h(changed) }
        .to raise_error(PriceWaterfall::InvalidAmount, /\Aresult\.entries\[3\]: entry after must be/)
    end

    it "names an entry that is not a Hash once" do
      expect { described_class.from_h({ entries: [1] }) }
        .to raise_error(PriceWaterfall::InvalidAmount, "result.entries[0]: must be a Hash, got 1")
    end

    it "names missing entries" do
      expect { described_class.from_h({ cents: 0 }) }
        .to raise_error(PriceWaterfall::InvalidAmount, "result: missing entries")
    end

    it "rejects cents that are not an Integer, even when they read the same" do
      expect { described_class.from_h(result.to_h.merge(cents: "4140")) }
        .to raise_error(PriceWaterfall::InvalidAmount, /\Aresult cents must be a non-negative Integer of cents/)
    end

    it "shortens a long value in an error" do
      expect { described_class.from_h({ entries: [entries.first.to_h.merge(step: "\n#{"x" * 100}")] }) }
        .to raise_error(PriceWaterfall::InvalidAmount, /got "\\nx+\.\.\."\z/)
    end

    it "rejects something that is not a Hash" do
      expect { described_class.from_h([]) }
        .to raise_error(PriceWaterfall::InvalidAmount, "result: must be a Hash, got []")
    end
  end

  it "rejects changing cents, which comes from the entries" do
    expect { result.with(cents: 1) }
      .to raise_error(PriceWaterfall::InvalidAmount, "result can't change cents; change entries or version")
  end

  it "replaces the version with with" do
    expect(result.with(version: "v2")).to have_attributes(version: "v2", cents: 4140)
  end
end
