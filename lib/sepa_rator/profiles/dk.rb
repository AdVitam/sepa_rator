# frozen_string_literal: true

module SEPA
  module Profiles
    # DK (DFÜ-Abkommen, EBICS) GBIC3/GBIC5 subsets; v13/v12 have no DK schema: plain ISO.
    module DK
      SINGLE_INSTRUMENT = [Rules::SingleLocalInstrument.new].freeze
      # The GBIC3 PostalAddressSEPA only holds Ctry + AdrLine.
      LEGACY = { features: { charset: Charset::DK } }.freeze
      SCT = { **LEGACY, validators: Rules::SEPA_TRANSFER_WITH_TOWN + SINGLE_INSTRUMENT }.freeze
      SDD = { **LEGACY, validators: Rules::SEPA_COLLECTION_WITH_TOWN }.freeze

      SCT_03_GBIC3 = ProfileRegistry.register(
        EPC::SCT_03.with(id: 'dk.sct.03.gbic3', xsd_path: 'dk/pain.001.001.03_GBIC_3.xsd', **LEGACY,
                         validators: Rules::SEPA_TRANSFER + SINGLE_INSTRUMENT)
      )
      SCT_09_GBIC5 = ProfileRegistry.register(
        EPC::SCT_09.with(id: 'dk.sct.09.gbic5', xsd_path: 'dk/pain.001.001.09_GBIC_5.xsd', **SCT)
      )
      SCT_13_GBIC5 = ProfileRegistry.register(EPC::SCT_13.with(id: 'dk.sct.13.gbic5', **SCT))

      SDD_02_GBIC3 = ProfileRegistry.register(
        EPC::SDD_02.with(id: 'dk.sdd.02.gbic3', xsd_path: 'dk/pain.008.001.02_GBIC_3.xsd', **LEGACY)
      )
      SDD_08_GBIC5 = ProfileRegistry.register(
        EPC::SDD_08.with(id: 'dk.sdd.08.gbic5', xsd_path: 'dk/pain.008.001.08_GBIC_5.xsd', **SDD)
      )
      SDD_12_GBIC5 = ProfileRegistry.register(EPC::SDD_12.with(id: 'dk.sdd.12.gbic5', **SDD))
    end
  end
end
