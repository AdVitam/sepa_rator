# frozen_string_literal: true

module SEPA
  class DebtorAccount < Account
    # `debtor_*` is `Dbtr/Id`: some Finnish banks require it.
    convert :initiating_party_identifier, :initiating_party_scheme, :debtor_identifier, :debtor_identifier_scheme, to: :identifier

    validates_length_of :initiating_party_scheme, :debtor_identifier_scheme, maximum: 35
    # In lowercase, an ISO code would be written in `Prtry` and the bank would not read it.
    validates_each :initiating_party_scheme, :debtor_identifier_scheme, allow_nil: true do |record, field, scheme|
      code = scheme.upcase
      record.errors.add(field, 'must be uppercase') if scheme != code && XmlBuilder::ORGANISATION_SCHEME_CODES.include?(code)
    end
    validates_presence_of :initiating_party_identifier, if: :initiating_party_scheme
    validates_presence_of :debtor_identifier, if: :debtor_identifier_scheme

    def initiating_party_id(builder, profile)
      XmlBuilder.build_organisation_id(builder, profile, initiating_party_identifier, scheme: initiating_party_scheme, sender: self)
    end

    def initiating_party_identifiers = [*super, *initiating_party_identifier]

    def references = { initiating_party_identifier: initiating_party_identifier, debtor_identifier: debtor_identifier }
  end
end
