# frozen_string_literal: true

# Loaded only by `rake spec` (see Rakefile) so single spec files can run without the coverage gate.
require "simplecov"

SimpleCov.minimum_coverage line: 100, branch: 100
