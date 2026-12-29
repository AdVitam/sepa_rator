# frozen_string_literal: true

module SEPA
  module Builders
    module Transaction
      class RemittanceInformation < Stage
        # `DocumentType3Code`; any other type, such as the Swiss `QRR`, is proprietary.
        REFERENCE_TYPE_CODES = %w[RADM RPIN FXDR DISP PUOR SCOR].freeze

        def call
          return unless transaction.remittance_information || structured?

          builder.RmtInf do
            builder.Ustrd(transaction.remittance_information) if transaction.remittance_information
            build_structured if structured?
          end
        end

        private

        def structured?
          transaction.structured_remittance_information || transaction.additional_remittance_information
        end

        def build_structured
          builder.Strd do
            build_creditor_reference if transaction.structured_remittance_information
            transaction.additional_remittance_information&.each { |info| builder.AddtlRmtInf(info) }
          end
        end

        def build_creditor_reference
          type = transaction.structured_remittance_reference_type || 'SCOR'

          builder.CdtrRefInf do
            builder.Tp do
              builder.CdOrPrtry { REFERENCE_TYPE_CODES.include?(type) ? builder.Cd(type) : builder.Prtry(type) }
              builder.Issr(transaction.structured_remittance_issuer) if transaction.structured_remittance_issuer
            end
            builder.Ref(transaction.structured_remittance_information)
          end
        end
      end
    end
  end
end
