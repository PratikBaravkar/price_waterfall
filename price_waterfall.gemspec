# frozen_string_literal: true

require_relative "lib/price_waterfall/version"

Gem::Specification.new do |spec|
  spec.name = "price_waterfall"
  spec.version = PriceWaterfall::VERSION
  spec.authors = ["Pratik Baravkar"]
  spec.email = ["baravkarpratik5@gmail.com"]

  spec.summary = "Ruby gem for layered, explainable price calculation in integer cents."
  spec.description = <<~DESC.tr("\n", " ").strip
    Define a pricing waterfall (base price, overrides, percentage and fixed discounts,
    volume tiers, rounding) with a small Ruby DSL, or load the same rules as data from
    JSON, YAML or a database, validated with every problem's path for admin forms.
    Custom step types, value sources and operators are registered in Ruby, so stored
    rules never run code. Every result returns the final price in integer cents plus a
    step-by-step trace explaining how it was reached. Pure Ruby, no runtime
    dependencies, works with or without Rails.
  DESC
  spec.homepage = "https://github.com/PratikBaravkar/price_waterfall"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2.0"

  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["documentation_uri"] = "https://rubydoc.info/gems/price_waterfall"
  spec.metadata["changelog_uri"] = "#{spec.homepage}/blob/main/CHANGELOG.md"
  spec.metadata["bug_tracker_uri"] = "#{spec.homepage}/issues"
  spec.metadata["rubygems_mfa_required"] = "true"

  # Specify which files should be added to the gem when it is released.
  # The `git ls-files -z` loads the files in the RubyGem that have been added into git.
  gemspec = File.basename(__FILE__)
  spec.files = IO.popen(%w[git ls-files -z], chdir: __dir__, err: IO::NULL) do |ls|
    ls.readlines("\x0", chomp: true).reject do |f|
      (f == gemspec) ||
        f.start_with?(*%w[bin/ test/ spec/ features/ .git .github .rspec .rubocop .ruby-version appveyor Gemfile
                          Rakefile])
    end
  end
  spec.bindir = "exe"
  spec.executables = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]

  # No runtime dependencies by design; development dependencies live in the Gemfile.
end
