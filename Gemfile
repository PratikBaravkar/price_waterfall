# frozen_string_literal: true

source "https://rubygems.org"

# Specify your gem's dependencies in price_waterfall.gemspec
gemspec

gem "rake", "~> 13.0"

gem "rspec", "~> 3.0"
# Specs check that BigDecimal input is rejected; bigdecimal is a bundled (not default) gem since Ruby 3.4.
gem "bigdecimal", require: false

gem "rubocop", "~> 1.89"
gem "rubocop-performance", "~> 1.24", require: false
gem "rubocop-rake", "~> 0.7", require: false
gem "rubocop-rspec", "~> 3.5", require: false
# RuboCop dependency; parallel 2.x needs Ruby >= 3.3, but the lockfile must install on Ruby 3.2 (CI).
gem "parallel", "< 2", require: false

gem "simplecov", "~> 0.22", require: false

gem "yard", "~> 0.9", require: false
