# frozen_string_literal: true

RSpec.describe PriceWaterfall::Resolver do
  describe ".build" do
    it "passes a lambda through unchanged" do
      fn = ->(item, _ctx) { item[:qty] }
      expect(described_class.build(fn)).to equal(fn)
    end

    it "passes any object responding to call through unchanged" do
      callable = Class.new { def call(_item, _ctx) = 7 }.new
      expect(described_class.build(callable)).to equal(callable)
    end

    it "wraps an Integer in a literal" do
      expect(described_class.build(10)).to be_a(PriceWaterfall::Values::Literal)
    end

    it "wraps a String so it resolves to itself" do
      expect(described_class.build("12.5").call({}, {})).to eq("12.5")
    end

    it "wraps false so a literal condition can turn a step off" do
      expect(described_class.build(false).call({}, {})).to be(false)
    end

    context "with a callable's arity" do
      it "rejects a lambda taking no arguments" do
        expect { described_class.build(-> { 10 }) }
          .to raise_error(PriceWaterfall::ConfigurationError,
                          "callable must take (item, ctx), but it takes 0 arguments")
      end

      it "rejects a lambda taking three arguments" do
        expect { described_class.build(->(_a, _b, _c) { 10 }) }
          .to raise_error(PriceWaterfall::ConfigurationError, /takes 3 arguments\z/)
      end

      it "rejects a lambda needing more required arguments than given" do
        expect { described_class.build(->(_a, _b, _c, *_rest) { 10 }) }
          .to raise_error(PriceWaterfall::ConfigurationError, /takes 3 or more arguments/)
      end

      it "rejects a lambda taking one argument" do
        expect { described_class.build(->(_a) {}) }
          .to raise_error(PriceWaterfall::ConfigurationError, /takes 1 argument\z/)
      end

      it "rejects a lambda with too few optional arguments, naming the range" do
        expect { described_class.check_arity!(->(cents, _note = nil) { cents }, 3, "(cents, item, ctx)") }
          .to raise_error(PriceWaterfall::ConfigurationError,
                          "callable must take (cents, item, ctx), but it takes 1 to 2 arguments")
      end

      it "rejects a lambda with required keywords" do
        expect { described_class.build(->(_item, _ctx, scale:) { scale }) }
          .to raise_error(PriceWaterfall::ConfigurationError, /takes 2 arguments and required keywords/)
      end

      it "accepts a lambda with optional arguments" do
        fn = ->(_item, _ctx = nil, *_rest) { 10 }
        expect(described_class.build(fn)).to equal(fn)
      end

      it "accepts a proc whatever its parameters, as blocks ignore extra arguments" do
        fn = proc { 10 }
        expect(described_class.build(fn)).to equal(fn)
      end

      it "rejects a Method with the wrong arity" do
        expect { described_class.build(1.method(:+)) }
          .to raise_error(PriceWaterfall::ConfigurationError, /takes 1 argument/)
      end

      it "rejects an object whose call method has the wrong arity" do
        callable = Class.new { def call = 7 }.new
        expect { described_class.build(callable) }
          .to raise_error(PriceWaterfall::ConfigurationError, /takes 0 arguments/)
      end

      it "accepts an object that answers call through method_missing" do
        callable = Class.new do
          def respond_to_missing?(name, include_all = false) = name == :call || super
          def method_missing(name, *args) = name == :call ? args.size : super
        end.new
        expect(described_class.build(callable)).to equal(callable)
      end

      it "accepts an object that only overrides respond_to?, as its arity can't be read" do
        callable = Class.new { def respond_to?(name, *) = name == :call || super }.new
        expect(described_class.build(callable)).to equal(callable)
      end

      it "reads the arity of a callable that defines its own #method" do
        callable = Class.new do
          def method(*) = "GET"
          def call(item, _ctx) = item
        end.new
        expect(described_class.build(callable)).to equal(callable)
      end

      it "lets a NoMethodError from reading the arity through instead of skipping the check" do
        callable = Class.new do
          def respond_to?(name, *) = name == :call || super
          def respond_to_missing?(*) = nil.helper_that_does_not_exist
        end.new
        expect { described_class.build(callable) }.to raise_error(NoMethodError, /helper_that_does_not_exist/)
      end

      it "rejects a callable with its own #method when the arity is wrong" do
        callable = Class.new do
          def method(*) = "GET"
          def call = 1
        end.new
        expect { described_class.build(callable) }.to raise_error(PriceWaterfall::ConfigurationError, /takes 0/)
      end
    end
  end

  describe ".check_arity!" do
    it "accepts a lambda with the right number of arguments" do
      expect { described_class.check_arity!(->(_a, _b, _c) {}, 3, "(cents, item, ctx)") }.not_to raise_error
    end
  end
end
