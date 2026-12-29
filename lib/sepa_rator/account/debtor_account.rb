# frozen_string_literal: true

module SEPA
  class DebtorAccount < Account
    convert :initiating_party_identifier, :initiating_party_scheme, to: :identifier
    convert :initiating_party_lei, :initiating_party_bic, to: :code

    # Max256Text is v13 only; the XSD enforces the stricter limit of the older schemas.
    validates_length_of :initiating_party_identifier, maximum: 256
    validates_length_of :initiating_party_scheme, maximum: 35
    validates_with LEIValidator, field_name: :initiating_party_lei, message: 'is invalid'
    validates_with BICValidator, field_name: :initiating_party_bic, message: 'is invalid'
    validates_presence_of :initiating_party_identifier, if: :initiating_party_scheme

    def initiating_party_id(builder, profile)
      return if initiating_party_identifiers.empty?

      build_organisation_id(builder, initiating_party_identifier, profile,
                            lei: initiating_party_lei, org_bic: initiating_party_bic,
                            scheme: initiating_party_scheme)
    end

    def initiating_party_identifiers = [initiating_party_bic, initiating_party_lei, initiating_party_identifier].compact

    def references = { initiating_party_identifier: initiating_party_identifier }
  end
end
