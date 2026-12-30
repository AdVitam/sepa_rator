# frozen_string_literal: true

module SEPA
  module Builders
    module CreditTransfer
      class PaymentInformation < Builders::PaymentInformation
        PAYMENT_METHOD = 'TRF'
        TRANSACTION_TAG = :CdtTrfTxInf

        private

        def build_group(group)
          build_payment_type_information(group)
          build_requested_execution_date(group)
          build_debtor(message.account)
          builder.InstrForDbtrAgt(group.debtor_agent_instruction) if group.debtor_agent_instruction
          builder.ChrgBr(group.charge_bearer) if group.charge_bearer
        end

        def build_payment_type_information(group)
          return unless group.instruction_priority || group.service_level || group.local_instrument || group.category_purpose

          builder.PmtTpInf do
            builder.InstrPrty(group.instruction_priority) if group.instruction_priority
            builder.SvcLvl { builder.Cd(group.service_level) } if group.service_level
            builder.LclInstrm { builder.Cd(group.local_instrument) } if group.local_instrument
            builder.CtgyPurp { builder.Cd(group.category_purpose) } if group.category_purpose
          end
        end

        def build_requested_execution_date(group)
          date = group.requested_date.iso8601
          profile.features.wrap_date ? builder.ReqdExctnDt { builder.Dt(date) } : builder.ReqdExctnDt(date)
        end

        def build_debtor(account)
          XmlBuilder.build_party(builder, :Dbtr, account.name, account.address, account.contact_details) do
            XmlBuilder.build_organisation_id(builder, profile, account.debtor_identifier, scheme: account.debtor_identifier_scheme)
          end
          XmlBuilder.build_iban_account(builder, :DbtrAcct, account.iban)
          builder.DbtrAgt do
            XmlBuilder.build_financial_institution(builder, profile, account, clearing_id: account.clearing_id || iban_clearing_id(account))
          end
        end

        # The Swiss v09 XSD has no `Othr/Id NOTPROVIDED`. The IID keeps the leading zeros of the IBAN.
        def iban_clearing_id(account)
          Rules::Swiss.iid(account.iban) if profile.features.clearing_system && !account.bic
        end
      end
    end
  end
end
