# frozen_string_literal: true

# Runs every Ruby example in README.md, so the docs can't drift from the code.
#
# - A line ending in "# => value" checks that the expression before it equals the value. For a
#   long expression, "# => value" may go on the next line instead.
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
  def self.with_expectations(code)
    code.gsub(/\n[ \t]*# => /, " # => ")
        .gsub(/^(\s*)(.+?)\s+# => (.+)$/, "\\1expect(\\2).to eq(\\3)")
        .gsub(/^(\s*)(.+?)\s+# raises ([\w:]+)$/, "\\1expect { \\2 }.to raise_error(\\3)")
  end
end

RSpec.describe ReadmeExamples do
  it "has examples to run" do
    expect(described_class.blocks.count { |block| !block[:skip] }).to be > 3
  end

  described_class.blocks.reject { |block| block[:skip] }.each do |block|
    # The expectations are in the README code itself, added by with_expectations.
    it "runs the example at README.md:#{block[:line]}" do # rubocop:disable RSpec/NoExpectationExample
      instance_eval(described_class.with_expectations(block[:code]), ReadmeExamples::PATH, block[:line])
    end
  end
end
