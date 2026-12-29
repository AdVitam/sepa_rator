# frozen_string_literal: true

module SEPA
  module Rules
    # SPS: a QR reference goes with a QR-IBAN, and only in a non-SEPA payment.
    class Swiss < Base
      QR_IIDS = ('30000'..'31999')
      MODULO_10 = [0, 9, 4, 6, 8, 2, 7, 1, 3, 5].freeze

      # Bank code held in a Swiss or Liechtenstein IBAN.
      def self.iid(iban) = (iban[4, 5] if iban&.match?(/\A(CH|LI)/))
      def self.qr_iban?(iban) = QR_IIDS.cover?(iid(iban))

      def validate(record, profile)
        case record
        when CreditTransfer
          validate_agent(record.account, profile, 'account.')
          reject!(profile, 'account.iban must not be a QR-IBAN') if qr_iban?(record.account.iban)
        when CreditTransferTransaction
          validate_agent(record, profile)
          validate_reference(record, profile)
        end
      end

      private

      def validate_agent(record, profile, prefix = nil)
        reject!(profile, "#{prefix}bic and #{prefix}clearing_id are mutually exclusive") if record.bic && record.clearing_id
      end

      def validate_reference(record, profile)
        if record.structured_remittance_reference_type == 'QRR'
          validate_qr_reference(record, profile)
        elsif qr_iban?(record.iban)
          reject!(profile, 'iban is a QR-IBAN: it requires a structured_remittance_information of type "QRR"')
        end
      end

      def validate_qr_reference(record, profile)
        reject!(profile, 'a QRR reference requires a QR-IBAN (IID 30000 to 31999)') unless qr_iban?(record.iban)
        reject!(profile, 'a QRR reference is not allowed in a SEPA payment: set service_level to nil') if record.service_level == 'SEPA'
        return if valid_qr_reference?(record.structured_remittance_information)

        reject!(profile, 'structured_remittance_information is not a valid QR reference (27 digits, modulo 10 check digit)')
      end

      def qr_iban?(iban) = self.class.qr_iban?(iban)

      def valid_qr_reference?(reference)
        return false unless reference.match?(/\A\d{27}\z/)

        carry = reference[0..-2].each_char.reduce(0) { |acc, digit| MODULO_10[(acc + digit.to_i) % 10] }
        (10 - carry) % 10 == reference[-1].to_i
      end
    end
  end
end
