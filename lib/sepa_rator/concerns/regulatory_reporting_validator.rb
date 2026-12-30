# frozen_string_literal: true

module SEPA
  module RegulatoryReportingValidator
    include EntriesValidation

    REPORTING_KEYS = %i[indicator authority details].freeze
    AUTHORITY_KEYS = %i[name country].freeze
    DETAIL_KEYS = %i[type type_proprietary date country code amount information].freeze
    AMOUNT_KEYS = %i[value currency].freeze

    private

    def validate_regulatory_reportings
      each_entry(:regulatory_reportings, REPORTING_KEYS) do |reporting, label|
        known_entry?(:regulatory_reportings, reporting[:authority], AUTHORITY_KEYS, "#{label} authority") if reporting[:authority]
        each_entry(:regulatory_reportings, DETAIL_KEYS, entries: reporting[:details], name: "#{label} detail") do |detail, detail_label|
          validate_regulatory_detail(detail, detail_label)
        end
      end
    end

    def validate_regulatory_detail(detail, label)
      reject_reporting("#{label} type and type_proprietary are mutually exclusive") if detail[:type] && detail[:type_proprietary]
      reject_reporting("#{label} date must be a Date") unless detail[:date].nil? || detail[:date].is_a?(Date)
      validate_regulatory_amount(detail[:amount], "#{label} amount")
      Array(detail[:information]).each_with_index do |line, index|
        reject_reporting("#{label} information #{index} must be a String") unless line.is_a?(String)
      end
    end

    def validate_regulatory_amount(amount, label)
      return unless amount && known_entry?(:regulatory_reportings, amount, AMOUNT_KEYS, label)

      case amount[:value]
      when Integer, Float, BigDecimal then reject_reporting("#{label} value must be finite") unless amount[:value].finite?
      else reject_reporting("#{label} value must be numeric")
      end
    end

    def reject_reporting(message)
      errors.add(:regulatory_reportings, message)
    end
  end
end
