# frozen_string_literal: true

module SEPA
  module Profiles
    # Resolves `Message.new(country:, version:)`. Countries without their own
    # layer use the generic EPC one (`nil`).
    module CountryDefaults
      # EPC409-09 v8.0: scheme countries, plus the territories with their own country code.
      SEPA_COUNTRIES = %i[
        ad al at be bg ch cy cz de dk ee es fi fr gb gr hr hu ie is it li lt lu lv
        mc md me mk mt nl no pl pt ro rs se si sk sm va
        gg gi im je
      ].freeze

      LAYERS = { nil => EPC, fr: CFONB, de: DK, ch: SPS, at: AT, gb: GB, nl: NL }.freeze

      # Versions in force in the EPC and national guidelines.
      LATEST = { credit_transfer: :v09, direct_debit: :v08 }.freeze

      ProfileRegistry.register_countries(*SEPA_COUNTRIES)

      LAYERS.each do |country, layer|
        layer.constants.map { |name| layer.const_get(name) }.grep(Profile).each do |profile|
          version = :"v#{profile.iso_schema[-2..]}"
          [version, (:latest if version == LATEST[profile.family])].compact.each do |key|
            ProfileRegistry.set_country_default(family: profile.family, country: country, version: key, profile: profile)
          end
        end
      end
    end
  end
end
