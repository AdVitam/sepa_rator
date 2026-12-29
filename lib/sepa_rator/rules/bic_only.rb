# frozen_string_literal: true

module SEPA
  module Rules
    # EPC: a bank is known by its BIC, else yours is `NOTPROVIDED` and the creditor's is left out;
    # national bank codes stay domestic.
    class BicOnly < Base
      def validate(record, profile)
        reject!(profile, 'agent_lei requires the bic') if record.is_a?(CreditTransferTransaction) && record.agent_lei && !record.bic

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
