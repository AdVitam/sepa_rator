# frozen_string_literal: true

module SEPA
  class CreditorAccount < Account
    convert :creditor_identifier, to: :code

    validates_with CreditorIdentifierValidator, message: 'is invalid'

    # The EPC allows one identifier. Spanish banks require this one (AEB guide), in addition to `CdtrSchmeId`.
    def initiating_party_id(builder, profile)
      identifier = creditor_identifier if initiating_party_identifiers.empty? && profile.features.creditor_id_in_initiating_party
      XmlBuilder.build_organisation_id(builder, profile, identifier, sender: self)
    end

    def references = { creditor_identifier: creditor_identifier }
  end
end
