# frozen_string_literal: true

module SEPA
  module Profiles
    # NL (Betaalvereniging, Dutch Payments Association): the EPC rulebook
    # without unstructured addresses.
    module NL
      SCT = { validators: Rules::SEPA_TRANSFER_WITH_TOWN }.freeze
      SDD = { validators: Rules::SEPA_COLLECTION_WITH_TOWN }.freeze

      SCT_03 = ProfileRegistry.register(EPC::SCT_03.with(id: 'nl.sct.03', **SCT))
      SCT_09 = ProfileRegistry.register(EPC::SCT_09.with(id: 'nl.sct.09', **SCT))
      SCT_13 = ProfileRegistry.register(EPC::SCT_13.with(id: 'nl.sct.13', **SCT))

      SDD_02 = ProfileRegistry.register(EPC::SDD_02.with(id: 'nl.sdd.02', **SDD))
      SDD_08 = ProfileRegistry.register(EPC::SDD_08.with(id: 'nl.sdd.08', **SDD))
      SDD_12 = ProfileRegistry.register(EPC::SDD_12.with(id: 'nl.sdd.12', **SDD))
    end
  end
end
