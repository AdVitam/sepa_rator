# frozen_string_literal: true

module SEPA
  module Profiles
    # CFONB (French banks): the EPC rulebook as is, unstructured addresses included.
    module CFONB
      # The CFONB guide keeps the creditor identifier out of `InitgPty`.
      SDD = { features: { creditor_id_in_initiating_party: false } }.freeze

      SCT_03 = ProfileRegistry.register(EPC::SCT_03.with(id: 'cfonb.sct.03'))
      SCT_09 = ProfileRegistry.register(EPC::SCT_09.with(id: 'cfonb.sct.09'))
      SCT_13 = ProfileRegistry.register(EPC::SCT_13.with(id: 'cfonb.sct.13'))

      SDD_02 = ProfileRegistry.register(EPC::SDD_02.with(id: 'cfonb.sdd.02', **SDD))
      SDD_08 = ProfileRegistry.register(EPC::SDD_08.with(id: 'cfonb.sdd.08', **SDD))
      SDD_12 = ProfileRegistry.register(EPC::SDD_12.with(id: 'cfonb.sdd.12', **SDD))
    end
  end
end
