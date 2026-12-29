# frozen_string_literal: true

module SEPA
  module Builders
    module CreditTransfer
      module Transaction
        class CreditorAgent < Stage
          def call
            return unless transaction.bic || transaction.clearing_id || transaction.agent_lei

            builder.CdtrAgt do
              XmlBuilder.build_financial_institution(builder, profile, bic: transaction.bic, lei: transaction.agent_lei,
                                                                       clearing_id: transaction.clearing_id)
            end
          end
        end
      end
    end
  end
end
