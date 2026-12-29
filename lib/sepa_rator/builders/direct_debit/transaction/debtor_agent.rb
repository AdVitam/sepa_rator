# frozen_string_literal: true

module SEPA
  module Builders
    module DirectDebit
      module Transaction
        class DebtorAgent < Stage
          def call
            builder.DbtrAgt { XmlBuilder.build_financial_institution(builder, profile, transaction) }
          end
        end
      end
    end
  end
end
