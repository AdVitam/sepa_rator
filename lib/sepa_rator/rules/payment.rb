# frozen_string_literal: true

module SEPA
  module Rules
    # Each scheme maps a transaction field to its allowed values; a transaction must fit one scheme.
    class Payment < Base
      SEPA_AMOUNTS = (BigDecimal('0.01')..BigDecimal('999999999.99'))

      SEPA_TRANSFER = {
        currency: %w[EUR],
        service_level: %w[SEPA],
        local_instrument: [nil, 'INST'],
        charge_bearer: [nil, 'SLEV'],
        clearing_id: [nil],
        amount: SEPA_AMOUNTS
      }.each_value(&:freeze).freeze

      SEPA_COLLECTION = {
        currency: %w[EUR],
        local_instrument: %w[CORE B2B],
        sequence_type: %w[FRST OOFF RCUR FNAL],
        instruction_priority: [nil],
        charge_bearer: [nil, 'SLEV'],
        amount: SEPA_AMOUNTS
      }.each_value(&:freeze).freeze

      def initialize(*schemes)
        super()
        invalid = schemes.find { |scheme| !scheme.is_a?(Hash) || !scheme.values.all?(Enumerable) }
        raise ArgumentError, "a scheme maps each field to a list or a range of values, got #{invalid.inspect}" if invalid

        @schemes = schemes.freeze
        @fields = schemes.flat_map(&:keys).uniq.freeze
        freeze
      end

      def validate(record, profile)
        return unless record.is_a?(Transaction)

        @fields.reduce(@schemes) do |schemes, field|
          value = record.public_send(field)
          matching = schemes.select { |scheme| !scheme.key?(field) || scheme[field].include?(value) }
          next matching if matching.any?

          reject!(profile, "#{field} #{describe(value)} is not allowed, expected #{expected(schemes, field)}")
        end
      end

      private

      def expected(schemes, field)
        schemes.flat_map { |scheme| scheme[field] }.uniq.map { |value| describe(value) }.join(' or ')
      end

      def describe(value)
        case value
        when BigDecimal then value.to_s('F')
        when Range then "#{describe(value.begin)}..#{describe(value.end)}"
        else value.inspect
        end
      end
    end
  end
end
