# frozen_string_literal: true

module SEPA
  module Builders
    module CreditTransfer
      module Transaction
        # Plain text in older schemas, a structured `Cd` + `InstrInf` block in pain.001.001.13.
        class TxnInstructionForDebtorAgent < Stage
          def call
            code = transaction.instruction_for_debtor_agent_code
            text = transaction.instruction_for_debtor_agent
            return unless code || text

            # A code always takes the structured form, which a text-only schema then rejects.
            if code || profile.features.instr_for_dbtr_agt_format == :structured
              builder.InstrForDbtrAgt do
                builder.Cd(code) if code
                builder.InstrInf(text) if text
              end
            else
              builder.InstrForDbtrAgt(text)
            end
          end
        end
      end
    end
  end
end
