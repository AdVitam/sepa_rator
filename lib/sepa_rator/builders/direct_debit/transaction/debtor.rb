# frozen_string_literal: true

module SEPA
  module Builders
    module DirectDebit
      module Transaction
        class Debtor < Stage
          def call
            XmlBuilder.build_party(builder, :Dbtr, transaction.name, transaction.debtor_address, transaction.debtor_contact_details)
          end
        end
      end
    end
  end
end
