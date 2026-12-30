# frozen_string_literal: true

module SEPA
  module Profiles
    # Febelfin (Belgian banks): the EPC rulebook, with checked structured communications.
    module BE
      SCT = { validators: Rules::SEPA_TRANSFER + [Rules::BelgianReference.new] }.freeze
      # The v02 guide leaves the issuer optional.
      SDD_LEGACY = { validators: Rules::SEPA_COLLECTION + [Rules::BelgianReference.new] }.freeze
      SDD = { validators: Rules::SEPA_COLLECTION + [Rules::BelgianReference.new(issuer_required: true)] }.freeze

      SCT_03 = ProfileRegistry.register(EPC::SCT_03.with(id: 'be.sct.03', **SCT))
      SCT_09 = ProfileRegistry.register(EPC::SCT_09.with(id: 'be.sct.09', **SCT))
      SCT_13 = ProfileRegistry.register(EPC::SCT_13.with(id: 'be.sct.13', **SCT))

      SDD_02 = ProfileRegistry.register(EPC::SDD_02.with(id: 'be.sdd.02', **SDD_LEGACY))
      SDD_08 = ProfileRegistry.register(EPC::SDD_08.with(id: 'be.sdd.08', **SDD))
      SDD_12 = ProfileRegistry.register(EPC::SDD_12.with(id: 'be.sdd.12', **SDD))
    end
  end
end
