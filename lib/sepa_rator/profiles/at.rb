# frozen_string_literal: true

module SEPA
  module Profiles
    # The PSA XSDs, without the XSD 1.1 asserts libxml2 cannot load. v13/v12 have no PSA subset: plain ISO.
    module AT
      ISO_FEATURES = { charset: Charset::AT }.freeze
      PSA_FEATURES = { charset: Charset::AT, exclusive_initiating_party: true }.freeze
      SINGLE_PARTY = [Rules::SingleInitiatingParty.new].freeze
      # Same-day urgent transfers, which the PSA takes at payment block level only.
      SAME_DAY = Rules::Payment::SEPA_TRANSFER.merge(service_level: %w[SDVA], local_instrument: [nil]).each_value(&:freeze).freeze

      # The PSA v03/v02 PostalAddress6 only holds Ctry + AdrLine.
      SCT_03 = ProfileRegistry.register(
        EPC::SCT_03.with(id: 'at.sct.03', xsd_path: 'at/pain.001.001.03.at.004.xsd', features: PSA_FEATURES,
                         validators: Rules.sepa_transfer(Rules::ANY_ADDRESS, SAME_DAY) + SINGLE_PARTY)
      )
      SCT_09 = ProfileRegistry.register(
        EPC::SCT_09.with(id: 'at.sct.09', xsd_path: 'at/pain.001.001.09.at.005.xsd', features: PSA_FEATURES,
                         validators: Rules.sepa_transfer(Rules::TOWN_REQUIRED, SAME_DAY) + SINGLE_PARTY)
      )
      SCT_13 = ProfileRegistry.register(
        EPC::SCT_13.with(id: 'at.sct.13', features: ISO_FEATURES, validators: Rules::SEPA_TRANSFER_WITH_TOWN)
      )

      SDD_02 = ProfileRegistry.register(
        EPC::SDD_02.with(id: 'at.sdd.02', xsd_path: 'at/pain.008.001.02.at.004.xsd', features: PSA_FEATURES,
                         validators: Rules::SEPA_COLLECTION + SINGLE_PARTY)
      )
      SDD_08 = ProfileRegistry.register(
        EPC::SDD_08.with(id: 'at.sdd.08', xsd_path: 'at/pain.008.001.08.at.004.xsd', features: PSA_FEATURES,
                         validators: Rules::SEPA_COLLECTION_WITH_TOWN + SINGLE_PARTY)
      )
      SDD_12 = ProfileRegistry.register(
        EPC::SDD_12.with(id: 'at.sdd.12', features: ISO_FEATURES, validators: Rules::SEPA_COLLECTION_WITH_TOWN)
      )
    end
  end
end
