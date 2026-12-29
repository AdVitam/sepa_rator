# frozen_string_literal: true

module SEPA
  class CreditorAccount < Account
    convert :creditor_identifier, :initiating_party_lei, :initiating_party_bic, to: :code

    validates_with CreditorIdentifierValidator, message: 'is invalid'
    validates_with LEIValidator, field_name: :initiating_party_lei, message: 'is invalid'
    validates_with BICValidator, field_name: :initiating_party_bic, message: 'is invalid'

    def initiating_party_id(builder, profile)
      # Exclusive `InitgPty` allows a single `OrgId` child; the creditor
      # identifier still reaches the bank through `CdtrSchmeId`.
      identifier = creditor_identifier unless profile.features.exclusive_initiating_party
      build_organisation_id(builder, identifier, profile,
                            lei: initiating_party_lei, org_bic: initiating_party_bic)
    end

    def initiating_party_identifiers = [initiating_party_bic, initiating_party_lei].compact

    def references = { creditor_identifier: creditor_identifier }

    # Two accounts with the same signature serialise identically.
    def signature
      [name, iban, bic, agent_lei, clearing_id, creditor_identifier, address&.signature, contact_details&.signature]
    end
  end
end
