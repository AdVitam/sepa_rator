# frozen_string_literal: true

module SEPA
  module Profiles
    # EPC (European Payments Council) SEPA profiles: ISO XSDs plus the EPC
    # rulebook. National SEPA layers compose from EPC, not from ISO.
    module EPC
      SCT = { features: { charset: Charset::EPC }, validators: Rules::SEPA_TRANSFER }.freeze
      SDD = { features: { charset: Charset::EPC }, validators: Rules::SEPA_COLLECTION }.freeze

      SCT_03 = ProfileRegistry.register(ISO::SCT_03.with(id: 'epc.sct.03', **SCT))
      SCT_09 = ProfileRegistry.register(ISO::SCT_09.with(id: 'epc.sct.09', **SCT))
      SCT_13 = ProfileRegistry.register(ISO::SCT_13.with(id: 'epc.sct.13', **SCT))

      SDD_02 = ProfileRegistry.register(ISO::SDD_02.with(id: 'epc.sdd.02', **SDD))
      SDD_08 = ProfileRegistry.register(ISO::SDD_08.with(id: 'epc.sdd.08', **SDD))
      SDD_12 = ProfileRegistry.register(ISO::SDD_12.with(id: 'epc.sdd.12', **SDD))
    end
  end
end
