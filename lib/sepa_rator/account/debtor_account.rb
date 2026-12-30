# frozen_string_literal: true

module SEPA
  class DebtorAccount < Account
    # `debtor_*` is `Dbtr/Id`: the Finnish banks require it.
    convert :initiating_party_identifier, :initiating_party_scheme, :debtor_identifier, :debtor_identifier_scheme, to: :identifier

    # Max256Text is v13 only; the XSD enforces the stricter limit of the older schemas.
    validates_length_of :initiating_party_identifier, :debtor_identifier, maximum: 256
    validates_length_of :initiating_party_scheme, :debtor_identifier_scheme, maximum: 35
    validates_presence_of :initiating_party_identifier, if: :initiating_party_scheme
    validates_presence_of :debtor_identifier, if: :debtor_identifier_scheme

    def initiating_party_id(builder, profile)
      XmlBuilder.build_organisation_id(builder, profile, initiating_party_identifier, scheme: initiating_party_scheme, sender: self)
    end

    def initiating_party_identifiers = [*super, *initiating_party_identifier]

    def references = { initiating_party_identifier: initiating_party_identifier, debtor_identifier: debtor_identifier }
  end
end
