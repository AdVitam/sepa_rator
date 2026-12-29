# frozen_string_literal: true

module SEPA
  class Error < RuntimeError; end
  class ValidationError < Error; end

  # A typo such as `:fre` would otherwise fall back to the generic EPC profile.
  class UnknownCountryError < Error
    attr_reader :country, :known_countries

    def initialize(country:, known_countries:)
      @country = country
      @known_countries = known_countries
      super("Unknown country #{country.inspect}. Known SEPA countries: " \
            "#{known_countries.sort.inspect}. Pass `country: nil` to use the generic SEPA profile.")
    end
  end

  class UnsupportedVersionError < Error
    attr_reader :country, :version, :available_versions, :fallback_used

    def initialize(country:, version:, available_versions:, fallback_used: false)
      @country = country
      @version = version
      @available_versions = available_versions.dup.freeze
      @fallback_used = fallback_used

      scope =
        if fallback_used
          "country=#{country.inspect} (no dedicated profile — falling back to generic SEPA versions)"
        else
          "country=#{country.inspect}"
        end
      super("Version #{version.inspect} not supported for #{scope}. Available: #{@available_versions.inspect}")
    end
  end

  class SchemaValidationError < Error
    # @return [Array<String>] raw XSD messages; they can carry personal data
    attr_reader :validation_errors
    # @return [Array<String>] `EndToEndId` of the transactions the XSD rejects, all those of the
    #   payment block when the error is in the block itself
    attr_reader :transaction_references

    def initialize(message, validation_errors = [], transaction_references: [])
      @validation_errors = validation_errors
      @transaction_references = transaction_references
      super(message)
    end
  end
end
