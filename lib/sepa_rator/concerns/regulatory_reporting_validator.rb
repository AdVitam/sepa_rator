# frozen_string_literal: true

module SEPA
  module RegulatoryReportingValidator
    include EntriesValidation

    REGULATORY_INDICATORS = %w[CRED DEBT BOTH].freeze
    REPORTING_KEYS = %i[indicator authority details].freeze
    AUTHORITY_KEYS = %i[name country].freeze
    DETAIL_KEYS = %i[type type_proprietary date country code amount information].freeze
    AMOUNT_KEYS = %i[value currency].freeze
    COUNTRY_CODE_REGEX = /\A[A-Z]{2}\z/
    CURRENCY_CODE_REGEX = /\A[A-Z]{3}\z/

    private

    def validate_regulatory_reportings
      each_entry(:regulatory_reportings, REPORTING_KEYS) do |reporting, label|
        reject_reporting("#{label} indicator must be one of #{REGULATORY_INDICATORS.join(', ')}") unless [nil, *REGULATORY_INDICATORS].include?(reporting[:indicator])
        validate_regulatory_authority(reporting[:authority], "#{label} authority")
        each_entry(:regulatory_reportings, DETAIL_KEYS, entries: reporting[:details], name: "#{label} detail") do |detail, detail_label|
          validate_regulatory_detail(detail, detail_label)
        end
      end
      reject_reporting('maximum 10 entries') if regulatory_reportings.is_a?(Array) && regulatory_reportings.length > 10
    end

    def validate_regulatory_authority(authority, label)
      return unless authority && known_entry?(:regulatory_reportings, authority, AUTHORITY_KEYS, label)

      reject_reporting("#{label} name exceeds 140 characters") if authority[:name].to_s.length > 140
      validate_regulatory_country(authority[:country], label)
    end

    def validate_regulatory_detail(detail, label)
      { code: 10, type: 35, type_proprietary: 35 }.each do |field, maximum|
        reject_reporting("#{label} #{field} too long") if detail[field].to_s.length > maximum
      end
      reject_reporting("#{label} type and type_proprietary are mutually exclusive") if detail[:type] && detail[:type_proprietary]
      reject_reporting("#{label} date must be a Date") unless detail[:date].nil? || detail[:date].is_a?(Date)
      validate_regulatory_country(detail[:country], label)
      validate_regulatory_amount(detail[:amount], "#{label} amount")
      Array(detail[:information]).each_with_index do |line, index|
        reject_reporting("#{label} information #{index} must be a String of at most 35 characters") unless line.is_a?(String) && line.length <= 35
      end
    end

    def validate_regulatory_amount(amount, label)
      return unless amount && known_entry?(:regulatory_reportings, amount, AMOUNT_KEYS, label)
      return reject_reporting("#{label} must have :value and :currency") unless amount[:value] && amount[:currency]

      case amount[:value]
      when Integer, Float, BigDecimal then reject_reporting("#{label} value must be finite") unless amount[:value].finite?
      else reject_reporting("#{label} value must be numeric")
      end
      reject_reporting("#{label} currency invalid") unless amount[:currency].to_s.match?(CURRENCY_CODE_REGEX)
    end

    def validate_regulatory_country(country, label)
      reject_reporting("#{label} country must be a 2-letter code") unless country.nil? || country.to_s.match?(COUNTRY_CODE_REGEX)
    end

    def reject_reporting(message)
      errors.add(:regulatory_reportings, message)
    end
  end
end
