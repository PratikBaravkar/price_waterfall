# frozen_string_literal: true

require_relative "price_waterfall/version"
require_relative "price_waterfall/error"
require_relative "price_waterfall/configuration_error"
require_relative "price_waterfall/invalid_amount"
require_relative "price_waterfall/step_error"
require_relative "price_waterfall/rounding"
require_relative "price_waterfall/number"
require_relative "price_waterfall/percentage"
require_relative "price_waterfall/keys"
require_relative "price_waterfall/step_name"
require_relative "price_waterfall/user_code"
require_relative "price_waterfall/run"
require_relative "price_waterfall/registered"
require_relative "price_waterfall/timestamp"
require_relative "price_waterfall/values/literal"
require_relative "price_waterfall/values/path"
require_relative "price_waterfall/values/source"
require_relative "price_waterfall/values/list"
require_relative "price_waterfall/resolver"
require_relative "price_waterfall/conditions/reason"
require_relative "price_waterfall/conditions/compiled"
require_relative "price_waterfall/conditions/comparison"
require_relative "price_waterfall/conditions/group"
require_relative "price_waterfall/conditions/all"
require_relative "price_waterfall/conditions/any"
require_relative "price_waterfall/conditions/negation"
require_relative "price_waterfall/conditions/custom"
require_relative "price_waterfall/conditions/compiler"
require_relative "price_waterfall/time_window"
require_relative "price_waterfall/steps/cents"
require_relative "price_waterfall/steps/skipping"
require_relative "price_waterfall/steps/step"
require_relative "price_waterfall/steps/callable"
require_relative "price_waterfall/steps/base"
require_relative "price_waterfall/steps/override"
require_relative "price_waterfall/steps/percentage_change"
require_relative "price_waterfall/steps/percent"
require_relative "price_waterfall/steps/surcharge"
require_relative "price_waterfall/steps/amount"
require_relative "price_waterfall/steps/custom"
require_relative "price_waterfall/steps/tiered"
require_relative "price_waterfall/steps/round"
require_relative "price_waterfall/entry"
require_relative "price_waterfall/result"
require_relative "price_waterfall/pipeline"
require_relative "price_waterfall/builder/arguments"
require_relative "price_waterfall/builder"
require_relative "price_waterfall/registry"
require_relative "price_waterfall/loader"
require_relative "price_waterfall/loader/problems"
require_relative "price_waterfall/loader/step_entry"
require_relative "price_waterfall/loader/order"

# Layered, explainable price calculation in integer cents.
#
# Pure Ruby with no runtime dependencies. Every result carries the final price and a
# step-by-step trace of how it was reached.
module PriceWaterfall
  # Defines a pipeline with the {Builder} DSL.
  #
  # @param version [String, nil] the rule set's version, copied into every {Result}
  # @param sources [Hash{Symbol, String => #call}] value sources that data inputs may name
  # @param operators [Hash{Symbol, String => #call}] operators that data conditions may name
  # @param clock [#call, nil] clock for time-limited steps; defaults to +Time.now+
  # @param hide_values [Boolean] write condition reasons without the values read; see {Pipeline#initialize}
  # @param registry [Registry, nil] adds its sources and operators to +sources:+ and +operators:+,
  #   and is frozen
  # @yieldparam builder [Builder] when the block takes any parameters (+|p|+, +|*a|+), keeping the
  #   caller's +self+; a block with none runs with the builder as +self+. A block with parameters
  #   must take the builder positionally.
  # @return [Pipeline] frozen
  # @raise [ConfigurationError] if a step, a shared setting or the pipeline is invalid, no block
  #   is given, the block has parameters but can't take the builder as its first, or a lambda is
  #   given that can't take the builder as its one argument
  # @example
  #   pricing = PriceWaterfall.define do
  #     base { |item, _ctx| item[:list_price_cents] }
  #     percent :promo, 10, unless: { item: "net_price", eq: true }
  #     rounding :half_up, to: 5
  #   end
  #   pricing.call({ list_price_cents: 4599 }).cents  # => 4140
  def self.define(version: nil, sources: {}, operators: {}, clock: nil, hide_values: false, registry: nil, &block)
    Builder.check_block!(block)
    builder = Builder.new(**Builder.with_registry(Registry.check!(registry)&.freeze, sources:, operators:), clock:)
    block.parameters.empty? ? builder.instance_eval(&block) : yield(builder)
    Pipeline.new(builder.steps, version:, hide_values:)
  end

  # Builds a pipeline from rules written as data, so they can live in a JSON file, a YAML file or a
  # database column and change without a deploy. Parsing is up to you: +load+ takes a Hash.
  #
  # @param config [Hash] +version+ (optional) and +steps+, a list of step entries such as
  #   +{ "type": "percent", "name": "promo", "value": 10, "if": { ... } }+; keys may be Strings
  #   or Symbols
  # @param registry [Registry, nil] custom step types, sources and operators the config may name;
  #   frozen once loaded
  # @param clock [#call, nil] clock for time-limited steps; defaults to +Time.now+
  # @param hide_values [Boolean] see {Pipeline#initialize}
  # @return [Pipeline] frozen
  # @raise [ConfigurationError] naming the first problem and where it is:
  #   +steps[3].if.all[0]: unknown key "equals" (expected one of: ...)+
  # @example
  #   pricing = PriceWaterfall.load(JSON.parse(File.read("pricing.json")))
  def self.load(config, registry: nil, clock: nil, hide_values: false)
    TimeWindow.check_clock!(clock)
    Registry.check!(registry)&.freeze
    Loader.new(config, registry:, clock:).pipeline(hide_values:)
  end

  # Checks rules written as data without building them, for an admin form that checks a change
  # before saving it.
  #
  # @param config [Hash] as for {.load}
  # @param registry [Registry, nil] as for {.load}; not frozen
  # @return [Array<Hash{Symbol => String}>] every problem as +{ path:, message: }+, in order; empty
  #   when the config is valid
  # @example
  #   PriceWaterfall.validate({ steps: [{ type: "percent", name: "promo", value: 150 }] })
  #   # => [{ path: "steps[0]", message: "percentage must be between 0 and 100, got 150" },
  #   #     { path: "steps[0]", message: "the first step must be a base" }]
  def self.validate(config, registry: nil)
    Loader.new(config, registry: Registry.check!(registry)).problems.map(&:to_h)
  end
end
