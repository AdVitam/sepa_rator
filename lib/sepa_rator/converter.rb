# frozen_string_literal: true

module SEPA
  module Converter
    KINDS = %i[text identifier code verbatim decimal date nested].freeze
    CHARSET_KINDS = %i[text identifier nested].freeze
    # Single values of the nested hashes; `information`, which is a text, can also be a list.
    NESTED_KINDS = {
      code: :code, indicator: :code, country: :code, currency: :code, channel_type: :code,
      name: :text, type: :text, type_proprietary: :text, instruction_info: :text,
      id: :verbatim, date: :date, value: :number
    }.freeze
    ISO_DATE = /\A\d{4}-\d{2}-\d{2}\z/

    # `converted_attributes` holds the kind of each attribute, inherited ones included. `charset_variables` is
    # derived from it when the class loads: `apply_charset` runs on every transaction.
    def self.extended(model)
      super
      model.class_attribute :converted_attributes, :charset_variables, instance_accessor: false, default: {}.freeze
    end

    # A blank `text`, `verbatim` or `nested` value becomes nil. A blank code, identifier or
    # date stays, for the validation to refuse: dropping it could change the payment.
    def convert(*attributes, to:)
      raise ArgumentError, "Converter '#{to}' does not exist!" unless KINDS.include?(to)

      attr_reader(*attributes)

      self.converted_attributes = converted_attributes.merge(attributes.to_h { |attribute| [attribute, to] }).freeze
      self.charset_variables = converted_attributes.select { |_attribute, kind| CHARSET_KINDS.include?(kind) }
                                                   .transform_keys { |attribute| :"@#{attribute}" }.freeze
      attributes.each do |attribute|
        variable = :"@#{attribute}"
        define_method(:"#{attribute}=") do |value|
          Converter.refuse_opaque(attribute, value) unless to == :nested
          instance_variable_set(variable, Converter.public_send(to, value))
        end
      end
    end

    class << self
      def text(value) = Charset.sanitize(value).presence
      # Text the character set leaves alone.
      def verbatim(value) = text(value)&.tr(Charset::INVALID, '.').freeze

      def identifier(value) = Charset.sanitize(value)

      # Never rewritten, a mandate reference would name another mandate: left empty, for the validation to refuse.
      def code(value)
        return if value.nil?

        value = Charset.utf8(value).strip
        value.match?(Charset::UNWRITABLE) ? '' : value.freeze
      end

      def number(value) = value.is_a?(Numeric) ? value : text(value)

      # A boolean, a collection, or an object without a text of its own, would be written in its Ruby form.
      def refuse_opaque(attribute, value)
        return if value.nil? || value.is_a?(String)
        return unless [true, false].include?(value) || value.respond_to?(:to_h) || value.to_s.start_with?('#<')

        raise SEPA::ValidationError, "#{attribute} must be a text, a number or a date, got #{value.class}"
      end

      def decimal(value)
        return unless value

        value = BigDecimal(value.to_s, exception: false)
        value.round(2) if value&.finite?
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
        copy(value) { |entry, key| public_send(NESTED_KINDS.fetch(key, :text), entry) }
      end

      def nested_charset(value, charset)
        copy(value) { |entry, key| NESTED_KINDS.fetch(key, :text) == :text ? charset.text(entry) : entry }
      end

      private

      # Frozen copy of nested arrays and hashes, without their blank texts nor their empty entries.
      def copy(value, key = nil, &)
        refuse_opaque(key || 'an entry', value) if NESTED_KINDS.key?(key) || !(value.is_a?(Array) || value.is_a?(Hash))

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
