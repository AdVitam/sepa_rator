# frozen_string_literal: true

module SEPA
  module Builders
    module CreditTransfer
      module Transaction
        class Creditor < Stage
          def call
            XmlBuilder.build_party(builder, :Cdtr, transaction.name, transaction.creditor_address, transaction.creditor_contact_details)
          end
        end
      end
    end
  end
end
