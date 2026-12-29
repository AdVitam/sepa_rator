# frozen_string_literal: true

module SEPA
  module Profiles
    # CFONB (French banks): the EPC rulebook, unstructured addresses included.
    module CFONB
      SCT = { validators: Rules::SEPA_TRANSFER + [Rules::PayerAddress.new] }.freeze
      # The CFONB guide keeps the creditor identifier out of `InitgPty`.
      SDD = { features: { creditor_id_in_initiating_party: false } }.freeze

      SCT_03 = ProfileRegistry.register(EPC::SCT_03.with(id: 'cfonb.sct.03', **SCT))
      SCT_09 = ProfileRegistry.register(EPC::SCT_09.with(id: 'cfonb.sct.09', **SCT))
      SCT_13 = ProfileRegistry.register(EPC::SCT_13.with(id: 'cfonb.sct.13', **SCT))

      SDD_02 = ProfileRegistry.register(EPC::SDD_02.with(id: 'cfonb.sdd.02', **SDD))
      SDD_08 = ProfileRegistry.register(EPC::SDD_08.with(id: 'cfonb.sdd.08', **SDD))
      SDD_12 = ProfileRegistry.register(EPC::SDD_12.with(id: 'cfonb.sdd.12', **SDD))
    end
  end
end
