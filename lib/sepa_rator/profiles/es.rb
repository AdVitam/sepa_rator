# frozen_string_literal: true

module SEPA
  module Profiles
    # AEB (Spanish banks): the EPC rulebook, instant transfers in a file of their own.
    module ES
      SAME_DAY = Rules::Payment::SEPA_TRANSFER.merge(local_instrument: %w[SDCL]).each_value(&:freeze).freeze
      SCT = {
        validators: Rules.sepa_transfer(Rules::ANY_ADDRESS, SAME_DAY) + [Rules::PayerAddress.new, Rules::SeparateInstant.new]
      }.freeze

      SCT_03 = ProfileRegistry.register(EPC::SCT_03.with(id: 'es.sct.03', **SCT))
      SCT_09 = ProfileRegistry.register(EPC::SCT_09.with(id: 'es.sct.09', **SCT))
      SCT_13 = ProfileRegistry.register(EPC::SCT_13.with(id: 'es.sct.13', **SCT))

      SDD_02 = ProfileRegistry.register(EPC::SDD_02.with(id: 'es.sdd.02'))
      SDD_08 = ProfileRegistry.register(EPC::SDD_08.with(id: 'es.sdd.08'))
      SDD_12 = ProfileRegistry.register(EPC::SDD_12.with(id: 'es.sdd.12'))
    end
  end
end
