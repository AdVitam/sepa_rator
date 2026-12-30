# frozen_string_literal: true

module SEPA
  module Rules
    # Febelfin: a `BBA` reference (OGM-VCS) has 12 digits, the last two being the first ten modulo 97, or 97 for 0.
    class BelgianReference < Base
      ISSUERS = %w[BBA ISO].freeze

      def initialize(issuer_required: false)
        super()
        @issuer_required = issuer_required
        freeze
      end

      def validate(record, profile)
        return unless record.is_a?(Transaction) && record.structured_remittance_information

        issuer = record.structured_remittance_issuer
        reject!(profile, "structured_remittance_issuer #{issuer.inspect} is not allowed, expected \"BBA\" or \"ISO\"") if @issuer_required && !ISSUERS.include?(issuer)
        return if issuer != 'BBA' || valid_ogm?(record.structured_remittance_information)

        reject!(profile, 'structured_remittance_information is not a valid BBA reference (12 digits without "+" nor "/", modulo 97 check digits)')
      end

      private

      def valid_ogm?(reference)
        return false unless reference.match?(/\A\d{12}\z/)

        remainder = reference[0, 10].to_i % 97
        reference[10, 2].to_i == (remainder.zero? ? 97 : remainder)
      end
    end
  end
end
