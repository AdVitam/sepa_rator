# frozen_string_literal: true

module SEPA
  class Account
    include ActiveModel::Model
    include CharsetApplicable
    extend Converter

    attr_accessor :address, :contact_details

    convert :name, to: :text
    convert :iban, :bic, :agent_lei, :initiating_party_lei, :initiating_party_bic, to: :code
    # National bank code (`ClrSysMmbId`), an alternative to the BIC.
    convert :clearing_id, to: :code

    validates_length_of :name, within: 1..70
    validates_length_of :clearing_id, within: 1..35, allow_nil: true
    validates_with BICValidator, message: 'is invalid'
    validates_with IBANValidator
    validates_with LEIValidator, field_name: :agent_lei, message: 'is invalid'
    validates_with LEIValidator, field_name: :initiating_party_lei, message: 'is invalid'
    validates_with BICValidator, field_name: :initiating_party_bic, message: 'is invalid'
    validates_with NestedModelValidator, attributes: :address, with: Address
    validates_with NestedModelValidator, attributes: :contact_details, with: ContactDetails

    # @param _builder [Nokogiri::XML::Builder]
    # @param _profile [SEPA::Profile]
    # @abstract Override in subclasses to emit an `<Id>` block inside `<InitgPty>`.
    def initiating_party_id(_builder, _profile); end

    # @return [Array<String>] identifiers the caller set for `InitgPty/Id`
    def initiating_party_identifiers = [initiating_party_bic, initiating_party_lei].compact

    # Identifiers checked by the profile's {Rules}.
    # @abstract
    def references = {}.freeze

    protected

    def build_organisation_id(builder, profile, identifier, scheme: nil)
      return unless identifier || initiating_party_bic || initiating_party_lei

      builder.Id do
        builder.OrgId do
          builder.__send__(profile.features.org_bic_tag, initiating_party_bic) if initiating_party_bic
          builder.LEI(initiating_party_lei) if initiating_party_lei
          if identifier
            builder.Othr do
              builder.Id(identifier)
              builder.SchmeNm { builder.Prtry(scheme) } if scheme
            end
          end
        end
      end
    end
  end
end
