# frozen_string_literal: true

module SEPA
  class CreditorAccount < Account
    convert :creditor_identifier, to: :code

    validates_with CreditorIdentifierValidator, message: 'is invalid'

    def initiating_party_id(builder, profile)
      # Exclusive `InitgPty` allows a single `OrgId` child; the creditor
      # identifier still reaches the bank through `CdtrSchmeId`.
      identifier = creditor_identifier unless profile.features.exclusive_initiating_party
      build_organisation_id(builder, profile, identifier)
    end

    def references = { creditor_identifier: creditor_identifier }
  end
end
