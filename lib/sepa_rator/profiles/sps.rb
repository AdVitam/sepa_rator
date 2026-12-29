# frozen_string_literal: true

module SEPA
  module Profiles
    # Swiss Payment Standards (SIX). Composes from ISO, not EPC: domestic
    # payments are in CHF or EUR, outside the SEPA scheme.
    module SPS
      SEPA_PAYMENT = Rules::Payment::SEPA_TRANSFER.merge(
        local_instrument: [nil, 'INST', 'ITP'],
        charge_bearer: [nil, 'SLEV', 'SHAR']
      ).each_value(&:freeze).freeze

      DOMESTIC_PAYMENT = {
        currency: %w[CHF EUR],
        service_level: [nil],
        local_instrument: [nil],
        amount: BigDecimal('0.01')..BigDecimal('9999999999.99')
      }.each_value(&:freeze).freeze

      DOMESTIC_INSTANT = DOMESTIC_PAYMENT.merge(currency: %w[CHF], local_instrument: %w[INST ITP]).each_value(&:freeze).freeze

      SCT = {
        features: { charset: Charset::SPS, clearing_system: 'CHBCC' },
        validators: [
          Rules::Payment.new(SEPA_PAYMENT, DOMESTIC_PAYMENT, DOMESTIC_INSTANT),
          Rules::Swiss.new,
          Rules::References.new,
          Rules::TOWN_REQUIRED
        ]
      }.freeze
      # CHF direct debits (LSV+/BDD) are a separate domestic scheme, not covered here.
      SDD = { features: { charset: Charset::SPS }, validators: Rules::SEPA_COLLECTION_WITH_TOWN }.freeze

      SCT_03 = ProfileRegistry.register(ISO::SCT_03.with(id: 'sps.sct.03', **SCT))
      SCT_09 = ProfileRegistry.register(
        ISO::SCT_09.with(id: 'sps.sct.09', xsd_path: 'sps/pain.001.001.09.ch.03.xsd', **SCT)
      )
      SCT_13 = ProfileRegistry.register(ISO::SCT_13.with(id: 'sps.sct.13', **SCT))

      SDD_02 = ProfileRegistry.register(ISO::SDD_02.with(id: 'sps.sdd.02', **SDD))
      SDD_08 = ProfileRegistry.register(ISO::SDD_08.with(id: 'sps.sdd.08', **SDD))
      SDD_12 = ProfileRegistry.register(ISO::SDD_12.with(id: 'sps.sdd.12', **SDD))
    end
  end
end
