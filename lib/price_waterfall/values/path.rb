# frozen_string_literal: true

module PriceWaterfall
  module Values
    # Reads a value from the item or the context by a dotted path, as described in data:
    # +{ item: "qty" }+, +{ ctx: "customer.group" }+, or with a lookup key,
    # +{ ctx: "price_list", key: { item: "sku" } }+ for +ctx[:price_list][item[:sku]]+.
    #
    # Only Hashes are read, by key, never by calling methods, so a config can't run code. Each
    # path segment is tried as a Symbol, then as a String. Anything missing, or a value that isn't a
    # Hash along the way, gives +nil+, which steps treat as "skip" / "no override". A Hash's default
    # value is never used, and a lookup key that resolves to +nil+ finds nothing.
    class Path
      include Builtin

      # @return [Symbol] +:item+ or +:ctx+
      attr_reader :root
      # @return [Array<String>] the path's segments
      attr_reader :segments
      # @return [#call, nil] resolver for the lookup key, if any
      attr_reader :key

      # @param root [Symbol] +:item+ or +:ctx+
      # @param path [String, Symbol] dotted path such as "customer.group"
      # @param key [#call, nil] resolver for a final lookup key
      # @param at [String] where the description is, for error messages
      # @raise [ConfigurationError] if +path+ is not a String or Symbol made of non-blank segments
      def initialize(root, path, key: nil, at: "value")
        @root = root
        @segments = parse(path, at)
        @lookups = segments.map { |segment| [segment.to_sym, segment].freeze }.freeze
        @key = key
        freeze
      end

      # @param item [Object]
      # @param ctx [Object]
      # @return [Object, nil] the value at the path, or +nil+ if anything along it (or the lookup key)
      #   is missing
      def call(item, ctx)
        value = @lookups.reduce(root == :item ? item : ctx) { |data, (symbol, string)| read(data, symbol, string) }
        return value unless key

        lookup = key.call(item, ctx)
        return nil if lookup.nil?

        read(value, lookup, lookup.is_a?(String) ? lookup.to_sym : lookup.to_s)
      end

      private

      # Only keys the Hash has are read, so its default value or default proc never comes into play.
      def read(data, first, second)
        return nil unless data.is_a?(Hash)
        return data[first] if data.key?(first)

        data.key?(second) ? data[second] : nil
      end

      # A segment is matched exactly, so one with spaces around it could never be found.
      def segment?(segment) = !segment.strip.empty? && segment.strip == segment

      def parse(path, at)
        segments = path.is_a?(String) || path.is_a?(Symbol) ? path.to_s.split(".", -1) : []
        return segments.map(&:freeze).freeze if !segments.empty? && segments.all? { |s| segment?(s) }

        raise ConfigurationError, "#{at}: #{root} path must be a dotted String such as \"customer.group\", " \
                                  "without blank segments or spaces around them, got #{path.inspect}"
      end
    end
  end
end
