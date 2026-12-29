# frozen_string_literal: true

module SEPA
  module Builders
    module Transaction
      class UltimateDebtor < Stage
        def call
          return unless transaction.ultimate_debtor_name

          builder.UltmtDbtr { builder.Nm(transaction.ultimate_debtor_name) }
        end
      end
    end
  end
end
