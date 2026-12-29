# frozen_string_literal: true

module SEPA
  module Builders
    module Transaction
      class PaymentId < Stage
        def call
          builder.PmtId do
            builder.InstrId(transaction.instruction) if transaction.instruction
            builder.EndToEndId(transaction.reference)
            builder.UETR(transaction.uetr) if transaction.uetr
          end
        end
      end
    end
  end
end
