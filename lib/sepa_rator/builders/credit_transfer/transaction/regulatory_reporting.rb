# frozen_string_literal: true

module SEPA
  module Builders
    module CreditTransfer
      module Transaction
        # RegulatoryReporting3 (`:v3`) or RegulatoryReporting10 (`:v10`).
        class RegulatoryReporting < Stage
          def call
            transaction.regulatory_reportings&.each do |reporting|
              builder.RgltryRptg do
                builder.DbtCdtRptgInd(reporting[:indicator]) if reporting[:indicator]
                build_authority(reporting[:authority])
                reporting[:details]&.each { |detail| builder.Dtls { build_detail(detail) } }
              end
            end
          end

          private

          def v10? = profile.features.regulatory_reporting_version == :v10

          def build_authority(authority)
            return unless authority

            builder.Authrty do
              builder.Nm(authority[:name]) if authority[:name]
              builder.Ctry(authority[:country]) if authority[:country]
            end
          end

          # XSD order: Tp → Dt → Ctry → Cd/RptgCd → Amt → Inf
          def build_detail(detail)
            build_type(detail)
            builder.Dt(detail[:date].iso8601) if detail[:date]
            builder.Ctry(detail[:country]) if detail[:country]
            builder.__send__(v10? ? :RptgCd : :Cd, detail[:code]) if detail[:code]
            build_amount(detail[:amount])
            Array(detail[:information]).each { |information| builder.Inf(information) }
          end

          # `Prtry` only exists in v10: the v3 schemas reject it.
          def build_type(detail)
            if detail[:type_proprietary]
              builder.Tp { builder.Prtry(detail[:type_proprietary]) }
            elsif detail[:type]
              v10? ? builder.Tp { builder.Cd(detail[:type]) } : builder.Tp(detail[:type])
            end
          end

          def build_amount(amount)
            return unless amount

            value = amount[:value]
            value = value.round(5) if value.is_a?(Float) # binary noise: 0.1 + 0.2
            builder.Amt(XmlBuilder.format_amount(value), Ccy: amount[:currency])
          end
        end
      end
    end
  end
end
