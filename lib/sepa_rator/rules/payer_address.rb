# frozen_string_literal: true

module SEPA
  module Rules
    # EPC130-08: the address of the payer is mandatory when a bank is in a SEPA country outside the EEA.
    class PayerAddress < Base
      # IBAN prefixes, EPC409-09 v8.0. Guernsey, Jersey and the Isle of Man use GB.
      OUTSIDE_EEA = %w[AD AL CH GB GI MC MD ME MK RS SM VA].freeze
      # Decision 2010/259/EU: payments between France and Monaco are domestic.
      FRANCE_MONACO = %w[FR MC].freeze

      def validate(record, profile)
        case record
        when CreditTransfer
          field = 'account.address'
          index = record.transactions.index { |payment| outside_eea?(record.account, payment) } unless record.account.address
        when DirectDebit
          field = 'debtor_address'
          index = record.transactions.index { |payment| !payment.debtor_address && outside_eea?(payment.creditor_account || record.account, payment) }
        end
        return unless index

        reject!(profile, "#{field} is required: a bank of transaction #{index + 1} is outside the EEA")
      end

      private

      def outside_eea?(account, payment)
        ibans = [account.iban, payment.iban]
        ibans.any? { |iban| iban.start_with?(*OUTSIDE_EEA) } && !ibans.all? { |iban| iban.start_with?(*FRANCE_MONACO) }
      end
    end
  end
end
