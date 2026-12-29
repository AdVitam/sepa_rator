# frozen_string_literal: true

module SEPA
  module Rules
    # EPC: your own bank is known by its BIC, else `NOTPROVIDED`; national bank codes stay domestic.
    class BicOnly < Base
      def validate(record, profile)
        label, account = case record
                         when Message then ['account', record.account]
                         when DirectDebitTransaction then ['creditor_account', record.creditor_account]
                         end
        return unless account&.clearing_id

        reject!(profile, "#{label}.clearing_id is not allowed, use the bic")
      end
    end
  end
end
