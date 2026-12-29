# frozen_string_literal: true

module SEPA
  module Profiles
    # United Kingdom: CHAPS (GBP) and SEPA (EUR) on the ISO XSDs.
    module GB
      CHAPS = {
        currency: %w[GBP],
        service_level: [nil, 'URGP'],
        local_instrument: [nil],
        clearing_id: [nil]
      }.each_value(&:freeze).freeze

      SCT = {
        features: { charset: Charset::EPC },
        validators: [Rules::Payment.new(Rules::Payment::SEPA_TRANSFER, CHAPS), Rules::BicOnly.new, Rules::References.new, Rules::TOWN_REQUIRED]
      }.freeze
      # GBP direct debits go through Bacs (Standard 18), which is not ISO 20022.
      SDD = { features: { charset: Charset::EPC }, validators: Rules::SEPA_COLLECTION_WITH_TOWN }.freeze

      SCT_03 = ProfileRegistry.register(ISO::SCT_03.with(id: 'gb.sct.03', **SCT))
      SCT_09 = ProfileRegistry.register(ISO::SCT_09.with(id: 'gb.sct.09', **SCT))
      SCT_13 = ProfileRegistry.register(ISO::SCT_13.with(id: 'gb.sct.13', **SCT))

      SDD_02 = ProfileRegistry.register(ISO::SDD_02.with(id: 'gb.sdd.02', **SDD))
      SDD_08 = ProfileRegistry.register(ISO::SDD_08.with(id: 'gb.sdd.08', **SDD))
      SDD_12 = ProfileRegistry.register(ISO::SDD_12.with(id: 'gb.sdd.12', **SDD))
    end
  end
end
