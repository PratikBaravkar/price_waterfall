# frozen_string_literal: true

# Runs every Ruby example in README.md, so the docs can't drift from the code.
#
# - A line ending in "# => value" checks that the expression before it equals the value. For a
#   long expression, "# => value" (or "# raises") may go on the next line instead, right after
#   the expression.
# - A line ending in "# raises Some::Error" checks that the expression raises it.
# - A line ending in ".explain" followed by "# " comment lines checks that the trace is exactly
#   those lines.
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
  def self.with_expectations(code)
    joined(with_explain_output(code))
      .gsub(/^([ \t]*)(.+?)[ \t]+# => (.+)$/, "\\1expect(\\2).to eq(\\3)")
      .gsub(/^([ \t]*)(.+?)[ \t]+# raises ([\w:]+)$/, "\\1expect { \\2 }.to raise_error(\\3)")
  end

  # Turns an expression ending in ".explain", followed by "# " lines (not "# =>" or "# raises"),
  # into a check that it returns exactly those lines.
  def self.with_explain_output(code)
    code.gsub(/^([ \t]*)(\S.*\.explain)\n((?:[ \t]*# (?!=> |raises ).*\n)+)/) do
      indent, expression, output = Regexp.last_match.captures
      text = output.lines.map { |line| line.sub(/\A[ \t]*# /, "") }.join.chomp
      "#{indent}expect(#{expression}).to eq(#{text.inspect})\n"
    end
  end

  # Joins each "# =>" or "# raises" line onto the expression on the line right before it.
  # @raise [ArgumentError] if that line is blank, missing or already has a comment, so a "# =>"
  #   is never skipped or checked against the wrong expression
  def self.joined(code)
    code.lines.each_with_object([]) do |line, lines|
      next lines << line unless line.match?(/\A[ \t]*# (?:=>|raises) /)

      previous = lines.pop
      if previous.nil? || previous.strip.empty? || previous.match?(/(?:^|\s)#(?:\s|$)/)
        raise ArgumentError, "#{line.strip} must come right after an expression without a comment"
      end

      lines << "#{previous.chomp} #{line.strip}\n"
    end.join
  end
end

RSpec.describe ReadmeExamples do
  it "has examples to run" do
    expect(described_class.blocks.count { |block| !block[:skip] }).to be > 3
  end

  it "joins a \"# =>\" line onto the expression before it" do
    expect(described_class.with_expectations("x = 1 +\n  1\nx\n# => 2\n")).to eq("x = 1 +\n  1\nexpect(x).to eq(2)\n")
  end

  it "turns an explain call and the \"# \" lines after it into a check of the whole trace" do
    code = "r.explain\n# base  100  base\n# promo  90  -10 (10%)\nr.cents # => 90\n"
    expect(described_class.with_expectations(code))
      .to eq("expect(r.explain).to eq(\"base  100  base\\npromo  90  -10 (10%)\")\nexpect(r.cents).to eq(90)\n")
  end

  it "leaves an explain call followed by \"# =>\" to the usual check" do
    expect(described_class.with_expectations("r.explain\n# => \"x\"\n")).to eq("expect(r.explain).to eq(\"x\")\n")
  end

  it "rejects a \"# =>\" line it can't join onto the expression right before it" do
    ["x # note\n# => 1\n", "x\n# => 1\n# => 2\n", "x = 1\n\n# => 2\n", "# => 1\n"].each do |code|
      expect { described_class.with_expectations(code) }.to raise_error(ArgumentError, /must come right after/)
    end
  end

  described_class.blocks.reject { |block| block[:skip] }.each do |block|
    # The expectations are in the README code itself, added by with_expectations.
    it "runs the example at README.md:#{block[:line]}" do # rubocop:disable RSpec/NoExpectationExample
      instance_eval(described_class.with_expectations(block[:code]), ReadmeExamples::PATH, block[:line])
    end
  end
end
