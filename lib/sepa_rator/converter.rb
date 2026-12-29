# frozen_string_literal: true

module SEPA
  module Converter
    KINDS = %i[text identifier code verbatim decimal date nested].freeze
    CHARSET_KINDS = %i[text identifier nested].freeze
    NESTED_TEXTS = %i[additional_remittance_information name type type_proprietary information instruction_info].freeze
    NESTED_CODES = %i[code indicator country currency channel_type].freeze
    ISO_DATE = /\A\d{4}-\d{2}-\d{2}\z/

    # A blank `text`, `verbatim` or `nested` value becomes nil. A blank code, identifier or
    # date stays, for the validation to refuse: dropping it could change the payment.
    def convert(*attributes, **options)
      kind = options.fetch(:to)
      raise ArgumentError, "Converter '#{kind}' does not exist!" unless KINDS.include?(kind)

      attr_reader(*attributes)

      attributes.each do |attribute|
        charset_attributes[attribute] = kind if CHARSET_KINDS.include?(kind)
        define_method(:"#{attribute}=") do |value|
          Converter.refuse_collection(attribute, value) unless kind == :nested
          instance_variable_set(:"@#{attribute}", Converter.public_send(kind, value))
        end
      end
    end

    # @return [Hash{Symbol => Symbol}] kind of each attribute the profile's character set applies to
    def charset_attributes
      @charset_attributes ||= superclass.respond_to?(:charset_attributes) ? superclass.charset_attributes.dup : {}
    end

    class << self
      def text(value) = Charset.sanitize(value).presence
      # Text the character set leaves alone.
      alias verbatim text

      def code(value) = Charset.sanitize(value)
      alias identifier code

      def refuse_collection(attribute, value)
        raise SEPA::ValidationError, "#{attribute} must be a single value, got #{value.class}" if value.is_a?(Array) || value.is_a?(Hash)
      end

      def decimal(value)
        return unless value

        value = BigDecimal(value.to_s, exception: false)
        value.round(2) if value&.finite? && value.positive?
      end

      # Leaves anything that is not a date as is, for the validation to report.
      def date(value)
        return value.respond_to?(:to_date) ? value.to_date : value unless value.is_a?(String)

        value = code(value)
        value.match?(ISO_DATE) ? Date.iso8601(value) : value
      rescue Date::Error
        value
      end

      def nested(value)
        copy(value) do |entry, key|
          case key
          when :date then date(entry)
          when *NESTED_CODES then code(entry).freeze
          when :value then entry.is_a?(Numeric) ? entry : text(entry).freeze
          else text(entry).freeze
          end
        end
      end

      def nested_charset(value, attribute, charset)
        copy(value, attribute) { |entry, key| NESTED_TEXTS.include?(key) ? charset.text(entry).freeze : entry }
      end

      private

      # Frozen copy of nested arrays and hashes, without their blank texts nor their empty entries.
      def copy(value, key = nil, &)
        result = case value
                 when Array then value.filter_map { |entry| copy(entry, key, &) }
                 when Hash then value.to_h { |name, entry| [name.to_s.to_sym, copy(entry, name.to_s.to_sym, &)] }.compact
                 else return yield(value, key)
                 end
        result.freeze unless result.empty?
      end
    end
  end
end
