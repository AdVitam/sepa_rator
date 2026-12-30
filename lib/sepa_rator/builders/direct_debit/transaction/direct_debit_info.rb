# frozen_string_literal: true

module SEPA
  module Builders
    module DirectDebit
      module Transaction
        class DirectDebitInfo < Stage
          def call
            builder.DrctDbtTx do
              builder.MndtRltdInf do
                builder.MndtId(transaction.mandate_id)
                builder.DtOfSgntr(transaction.mandate_date_of_signature.iso8601)
                build_amendment_informations if transaction.amendment_informations?
                builder.ElctrncSgntr(transaction.electronic_signature) if transaction.electronic_signature
              end
            end
          end

          private

          def build_amendment_informations
            builder.AmdmntInd(true)
            builder.AmdmntInfDtls do
              builder.OrgnlMndtId(transaction.original_mandate_id) if transaction.original_mandate_id
              build_original_creditor_scheme if transaction.original_creditor_account
              build_original_debtor
            end
          end

          def build_original_debtor
            if transaction.original_debtor_account
              XmlBuilder.build_iban_account(builder, :OrgnlDbtrAcct, transaction.original_debtor_account)
            elsif transaction.same_mandate_new_debtor_agent
              build_smnda
            end
          end

          def build_smnda
            if profile.features.smnda_in_debtor_agent
              builder.OrgnlDbtrAgt { builder.FinInstnId { builder.Othr { builder.Id('SMNDA') } } }
            else
              builder.OrgnlDbtrAcct { builder.Id { builder.Othr { builder.Id('SMNDA') } } }
            end
          end

          def build_original_creditor_scheme
            original = transaction.original_creditor_account
            builder.OrgnlCdtrSchmeId do
              builder.Nm(original.name) if original.name
              XmlBuilder.build_postal_address(builder, original.address)
              XmlBuilder.build_creditor_identifier(builder, original.creditor_identifier) if original.creditor_identifier
              XmlBuilder.build_contact_details(builder, original.contact_details)
            end
          end
        end
      end
    end
  end
end
