# frozen_string_literal: true

module PriceWaterfall
  module Values
    # Reads a value from the item or the context by a dotted path, as described in data:
    # +{ item: "qty" }+, +{ ctx: "customer.group" }+, or with a lookup key,
    # +{ ctx: "price_list", key: { item: "sku" } }+ for +ctx[:price_list][item[:sku]]+.
    #
    # Only Hashes are read, by key, never by calling methods, so a config can't run code. Each
    # path segment is tried as a Symbol, then as a String; a lookup key is tried as it is, then in
    # its other String / Symbol form (an Integer key as both). Anything missing, or a value that
    # isn't a Hash along the way, gives +nil+, which steps treat as "skip" / "no override". A
    # Hash's default value is never used, and a lookup key that resolves to +nil+ finds nothing.
    #
    # The item or context itself must be a Hash (or +nil+, meaning no data): anything else, such as
    # a Struct or Rails' +ActionController::Parameters+, is a caller mistake and raises
    # {InvalidAmount} instead of silently reading +nil+.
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
      # @raise [InvalidAmount] if the item or context is neither a Hash nor +nil+
      def call(item, ctx)
        value = @lookups.reduce(root!(root == :item ? item : ctx)) { |data, names| read(data, names) }
        return value unless key

        lookup = key.call(item, ctx)
        lookup.nil? ? nil : read(value, Path.names_for(lookup))
      end

      # @return [String] how a trace names this path: +item.qty+, +ctx.price_list[item.sku]+
      def label
        text = "#{root}.#{segments.join(".")}"
        key ? "#{text}[#{Conditions::Reason.label(key)}]" : text
      end

      # @api private
      # @return [Array] the keys a lookup key is tried as: itself, then its other String / Symbol
      #   forms. A String with an invalid encoding can't be a Symbol, so it is only tried as it is.
      def self.names_for(lookup)
        case lookup
        when String then lookup.valid_encoding? ? [lookup, lookup.to_sym] : [lookup]
        when Symbol then [lookup, lookup.name]
        when Integer then [lookup, lookup.to_s, lookup.to_s.to_sym]
        else [lookup]
        end
      end

      private

      def root!(data)
        return data if data.nil? || data.is_a?(Hash)

        raise InvalidAmount, "#{root} must be a Hash to read #{segments.join(".").inspect}, got #{data.class} " \
                             "(pass a Hash you build, e.g. record.attributes)"
      end

      # Only keys the Hash has are read, so its default value or default proc never comes into play.
      def read(data, names)
        return nil unless data.is_a?(Hash)

        found = names.find { |name| data.key?(name) }
        found.nil? ? nil : data[found]
      end

      # A segment is matched exactly, so one with spaces around it could never be found.
      def segment?(segment) = !segment.strip.empty? && segment.strip == segment

      def split(path)
        text = path.is_a?(Symbol) ? path.name : path
        text.is_a?(String) && text.valid_encoding? ? text.split(".", -1) : []
      end

      def parse(path, at)
        segments = split(path)
        return segments.map(&:freeze).freeze if !segments.empty? && segments.all? { |s| segment?(s) }

        raise ConfigurationError, "#{at}: #{root} path must be a dotted String such as \"customer.group\", " \
                                  "without blank segments or spaces around them, got #{Conditions::Reason.show(path)}"
      end
    end
  end
end
