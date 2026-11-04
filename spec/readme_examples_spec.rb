# frozen_string_literal: true

# Runs every Ruby example in README.md, so the docs can't drift from the code.
#
# - A line ending in "# => value" checks that the expression before it equals the value. For a
#   long expression, "# => value" may go on the next line instead, after a line with no comment.
# - A line ending in "# raises Some::Error" checks that the expression raises it.
# - A block preceded by "<!-- readme-spec: skip ... -->" is not run (e.g. a planned API).
module ReadmeExamples
  PATH = File.expand_path("../README.md", __dir__)

  # @return [Array<Hash>] each Ruby block with its code, first line and whether to skip it
  def self.blocks
    text = File.read(PATH)
    text.to_enum(:scan, /(<!-- readme-spec: skip[^>]*-->\n)?```ruby\n(.*?)```/m).map do
      match = Regexp.last_match
      { skip: !match[1].nil?, code: match[2], line: text[0...match.begin(2)].count("\n") + 1 }
    end
  end

  # Turns the "# =>" and "# raises" annotations into expectations.
  # @raise [ArgumentError] if a "# =>" line follows a line that already has a comment, which
  #   can't be joined onto it
  def self.with_expectations(code)
    unjoinable = code[/^.*(?:^|\s)#(?:\s.*)?\n[ \t]*# => .*$/]
    raise ArgumentError, "\"# =>\" can't follow a comment:\n#{unjoinable}" if unjoinable

    code.gsub(/\n[ \t]*# => /, " # => ")
        .gsub(/^(\s*)(.+?)\s+# => (.+)$/, "\\1expect(\\2).to eq(\\3)")
        .gsub(/^(\s*)(.+?)\s+# raises ([\w:]+)$/, "\\1expect { \\2 }.to raise_error(\\3)")
  end
end

RSpec.describe ReadmeExamples do
  it "has examples to run" do
    expect(described_class.blocks.count { |block| !block[:skip] }).to be > 3
  end

  it "joins a \"# =>\" line onto the expression before it" do
    expect(described_class.with_expectations("x = 1 +\n  1\nx\n# => 2\n")).to eq("x = 1 +\n  1\nexpect(x).to eq(2)\n")
  end

  it "rejects a \"# =>\" line after a commented line, which it can't join" do
    ["x # note\n# => 1\n", "x\n# => 1\n# => 2\n"].each do |code|
      expect { described_class.with_expectations(code) }.to raise_error(ArgumentError, /can't follow a comment/)
    end
  end

  described_class.blocks.reject { |block| block[:skip] }.each do |block|
    # The expectations are in the README code itself, added by with_expectations.
    it "runs the example at README.md:#{block[:line]}" do # rubocop:disable RSpec/NoExpectationExample
      instance_eval(described_class.with_expectations(block[:code]), ReadmeExamples::PATH, block[:line])
    end
  end
end
