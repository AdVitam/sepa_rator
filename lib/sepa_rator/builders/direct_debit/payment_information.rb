# frozen_string_literal: true

module SEPA
  module Builders
    module DirectDebit
      class PaymentInformation < Builders::PaymentInformation
        PAYMENT_METHOD = 'DD'
        TRANSACTION_TAG = :DrctDbtTxInf

        private

        def build_group(group)
          build_payment_type_information(group)
          builder.ReqdColltnDt(group.requested_date.iso8601)
          build_creditor(group.account)
          builder.ChrgBr(group.charge_bearer)
          builder.CdtrSchmeId { XmlBuilder.build_creditor_identifier(builder, group.account.creditor_identifier) }
        end

        def build_payment_type_information(group)
          builder.PmtTpInf do
            builder.InstrPrty(group.instruction_priority) if group.instruction_priority
            builder.SvcLvl { builder.Cd('SEPA') }
            builder.LclInstrm { builder.Cd(group.local_instrument) }
            builder.SeqTp(group.sequence_type)
          end
        end

        def build_creditor(account)
          XmlBuilder.build_party(builder, :Cdtr, account.name, account.address, account.contact_details)
          XmlBuilder.build_iban_account(builder, :CdtrAcct, account.iban)
          builder.CdtrAgt do
            XmlBuilder.build_financial_institution(builder, profile, bic: account.bic, clearing_id: account.clearing_id, lei: account.agent_lei)
          end
        end
      end
    end
  end
end
