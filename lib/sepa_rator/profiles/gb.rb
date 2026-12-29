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
        validators: [Rules::Payment.new(Rules::Payment::SEPA_TRANSFER, CHAPS), Rules::BicOnly.new, Rules::References.new, Rules::ANY_ADDRESS]
      }.freeze

      SCT_03 = ProfileRegistry.register(ISO::SCT_03.with(id: 'gb.sct.03', **SCT))
      SCT_09 = ProfileRegistry.register(ISO::SCT_09.with(id: 'gb.sct.09', **SCT))
      SCT_13 = ProfileRegistry.register(ISO::SCT_13.with(id: 'gb.sct.13', **SCT))

      # Those in GBP go through Bacs (Standard 18), which is not ISO 20022.
      SDD_02 = ProfileRegistry.register(EPC::SDD_02.with(id: 'gb.sdd.02'))
      SDD_08 = ProfileRegistry.register(EPC::SDD_08.with(id: 'gb.sdd.08'))
      SDD_12 = ProfileRegistry.register(EPC::SDD_12.with(id: 'gb.sdd.12'))
    end
  end
end
