# frozen_string_literal: true

module SEPA
  ProfileFeatures = Data.define(
    :bic_tag,
    :wrap_date,
    :org_bic_tag,
    # `:text` or `:structured` (`Cd` + `InstrInf`, v13)
    :instr_for_dbtr_agt_format,
    :regulatory_reporting_version,
    :charset,
    # `ClrSysMmbId/ClrSysId/Cd` naming the national bank codes behind `clearing_id`
    :clearing_system,
    # PSA subsets: `InitgPty` holds exactly one of `Nm` or `Id`.
    :exclusive_initiating_party,
    # EPC AOS schemas carry SMNDA in `OrgnlDbtrAgt`; every later schema in `OrgnlDbtrAcct`.
    :smnda_in_debtor_agent
  ) do
    def self.default
      new(
        bic_tag: :BICFI,
        wrap_date: true,
        org_bic_tag: :AnyBIC,
        instr_for_dbtr_agt_format: :text,
        regulatory_reporting_version: :v3,
        charset: Charset::ISO,
        clearing_system: nil,
        exclusive_initiating_party: false,
        smnda_in_debtor_agent: false
      )
    end
  end

  PROFILE_FAMILIES = %i[credit_transfer direct_debit].freeze

  Profile = Data.define(
    :id,
    :family,
    :iso_schema,
    :xsd_path,
    :namespace,
    :features,
    :validators,
    :transaction_stages,
    :payment_info_stages,
    :group_header_stages
  ) do
    def initialize(**attrs)
      id = attrs[:id].inspect
      raise ArgumentError, "Profile id must be a String, got #{id}" unless attrs[:id].is_a?(String)
      raise ArgumentError, "Profile #{id} features must be a SEPA::ProfileFeatures, got #{attrs[:features].class}" unless attrs[:features].is_a?(ProfileFeatures)
      raise ArgumentError, "Profile #{id} has invalid family #{attrs[:family].inspect}; expected one of #{PROFILE_FAMILIES.inspect}" unless
        PROFILE_FAMILIES.include?(attrs[:family])

      { validators: :validate, transaction_stages: :call, payment_info_stages: :call, group_header_stages: :call }.each do |key, message|
        raise ArgumentError, "Profile #{id} #{key} must be an Array, got #{attrs[key].class}" unless attrs[key].is_a?(Array)

        attrs[key] = attrs[key].dup.freeze
        invalid = attrs[key].find { |entry| !entry.respond_to?(message) }
        raise ArgumentError, "Profile #{id} #{key} contains #{invalid.inspect} which does not respond to .#{message}" if invalid
      end

      super
    end

    # `features:` is merged into the current features; every other field is replaced.
    def with(features: {}, **overrides)
      super(features: self.features.with(**features), **overrides)
    end
  end

  class ProfileRegistry
    @profiles = {}
    # { family => { country_or_nil => { version => profile } } }
    @country_defaults = {}
    @known_countries = Set.new

    class << self
      def register(profile)
        existing = @profiles[profile.id]
        raise ArgumentError, "A different profile is already registered under #{profile.id.inspect}" if existing && !existing.equal?(profile)

        @profiles[profile.id] = profile
      end

      def [](profile_id)
        @profiles.fetch(profile_id.to_s) do
          raise ArgumentError, "Unknown profile: #{profile_id.inspect}"
        end
      end

      def all
        @profiles.values
      end

      # Allow-list behind `Message.new(country:)`, so that a typo (`:fre`) raises
      # instead of using the generic profile.
      def register_countries(*codes)
        @known_countries.merge(codes)
      end

      def known_country?(code)
        code.nil? || @known_countries.include?(code)
      end

      # Register a (family, country, version) → profile mapping used by
      # `Message.new(country:, version:)` to resolve the recommended profile.
      def set_country_default(family:, country:, version:, profile:)
        unless profile.family == family
          raise ArgumentError,
                "set_country_default: profile #{profile.id.inspect} is for family " \
                "#{profile.family.inspect}, not #{family.inspect}"
        end

        versions = ((@country_defaults[family] ||= {})[country] ||= {})
        existing = versions[version]
        if existing && !existing.equal?(profile)
          raise ArgumentError,
                "set_country_default: (#{family.inspect}, #{country.inspect}, #{version.inspect}) " \
                "already maps to #{existing.id.inspect}"
        end

        versions[version] = profile
      end

      # Resolve a (family, country, version) triple to the recommended profile.
      # Falls back to the generic `country: nil` entry when the requested
      # country is a known SEPA country without a dedicated profile.
      #
      # @raise [ArgumentError] when the family is unknown
      # @raise [SEPA::UnknownCountryError] when the country is not in the
      #   SEPA allow-list (catches typos)
      # @raise [SEPA::UnsupportedVersionError] when the version is unknown for
      #   the resolved country
      def recommended(family:, country: nil, version: :latest)
        raise SEPA::UnknownCountryError.new(country: country, known_countries: @known_countries.to_a) unless known_country?(country)

        per_country = @country_defaults.fetch(family) do
          raise ArgumentError, "Unknown family: #{family.inspect}"
        end

        fallback_used = per_country[country].nil?
        versions = per_country[country] || per_country[nil]
        raise ArgumentError, "No default profiles registered for family=#{family.inspect}" unless versions

        versions.fetch(version) do
          raise SEPA::UnsupportedVersionError.new(
            country: country, version: version,
            available_versions: versions.keys,
            fallback_used: fallback_used
          )
        end
      end
    end
  end
end
