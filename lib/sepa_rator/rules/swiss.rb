# frozen_string_literal: true

module SEPA
  module Rules
    # SPS: bank codes and structured references; a QR reference goes with a QR-IBAN.
    class Swiss < Base
      QR_IIDS = ('30000'..'31999')
      CREDITOR_REFERENCE = /\ARF\d{2}[A-Za-z0-9]{1,21}\z/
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
          reject!(profile, "local_instrument #{record.local_instrument.inspect} in CHF requires a CH or LI iban") if record.local_instrument && abroad?(record)
          reject!(profile, 'bic is required for an iban other than CH or LI, except in a SEPA payment') if record.bic.nil? && abroad?(record)
          validate_reference(record, profile)
        end
      end

      private

      def validate_agent(record, profile, prefix = nil)
        return unless record.clearing_id

        reject!(profile, "#{prefix}bic and #{prefix}clearing_id are mutually exclusive") if record.bic
        reject!(profile, "#{prefix}clearing_id is a Swiss bank code, it requires a CH or LI iban: use the bic instead") unless self.class.iid(record.iban)
      end

      def validate_reference(record, profile)
        type = record.structured_remittance_reference_type || 'SCOR'
        reject!(profile, 'iban is a QR-IBAN: it requires a structured_remittance_information of type "QRR"') if qr_iban?(record.iban) && type != 'QRR'
        return unless record.structured_remittance_information

        case type
        when 'SCOR' then validate_creditor_reference(record, profile)
        when 'QRR' then validate_qr_reference(record, profile)
        else reject!(profile, "structured_remittance_reference_type #{type.inspect} is not allowed, expected \"SCOR\" or \"QRR\"")
        end
      end

      def validate_qr_reference(record, profile)
        reject!(profile, 'a QRR reference requires a QR-IBAN (IID 30000 to 31999)') unless qr_iban?(record.iban)
        reject!(profile, 'a QRR reference is not allowed in a SEPA payment: set service_level to nil') if record.service_level == 'SEPA'
        return if valid_qr_reference?(record.structured_remittance_information)

        reject!(profile, 'structured_remittance_information is not a valid QR reference (27 digits, modulo 10 check digit)')
      end

      # Outside domestic payments, only the issuer `ISO` commits to an ISO 11649 reference.
      def validate_creditor_reference(record, profile)
        return unless domestic?(record) || record.structured_remittance_issuer == 'ISO'

        reference = record.structured_remittance_information
        return if reference.match?(CREDITOR_REFERENCE) && SEPA.mod97_valid?(reference[4..] + reference[0, 4])

        reject!(profile, 'structured_remittance_information is not a valid creditor reference (ISO 11649, RF and 2 check digits)')
      end

      def domestic?(record) = record.service_level != 'SEPA' && !self.class.iid(record.iban).nil?
      def abroad?(record) = record.service_level != 'SEPA' && self.class.iid(record.iban).nil?

      def qr_iban?(iban) = self.class.qr_iban?(iban)

      def valid_qr_reference?(reference)
        return false unless reference.match?(/\A\d{27}\z/)

        carry = reference[0..-2].each_char.reduce(0) { |acc, digit| MODULO_10[(acc + digit.to_i) % 10] }
        (10 - carry) % 10 == reference[-1].to_i
      end
    end
  end
end
