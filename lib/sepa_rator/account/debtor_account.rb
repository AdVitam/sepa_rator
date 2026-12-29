# frozen_string_literal: true

module SEPA
  class DebtorAccount < Account
    convert :initiating_party_identifier, :initiating_party_scheme, to: :identifier

    # Max256Text is v13 only; the XSD enforces the stricter limit of the older schemas.
    validates_length_of :initiating_party_identifier, maximum: 256
    validates_length_of :initiating_party_scheme, maximum: 35
    validates_presence_of :initiating_party_identifier, if: :initiating_party_scheme

    def initiating_party_id(builder, profile)
      return if initiating_party_identifiers.empty?

      build_organisation_id(builder, profile, initiating_party_identifier, scheme: initiating_party_scheme)
    end

    def initiating_party_identifiers = [*super, *initiating_party_identifier]

    def references = { initiating_party_identifier: initiating_party_identifier }
  end
end
