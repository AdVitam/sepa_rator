# frozen_string_literal: true

module SEPA
  class Account
    include ActiveModel::Model
    include CharsetApplicable
    extend Converter

    attr_accessor :address, :contact_details

    convert :name, to: :text
    convert :iban, :bic, :agent_lei, to: :code
    # National bank code (`ClrSysMmbId`), an alternative to the BIC.
    convert :clearing_id, to: :code

    validates_length_of :name, within: 1..70
    validates_length_of :clearing_id, within: 1..35, allow_nil: true
    validates_with BICValidator, message: 'is invalid'
    validates_with IBANValidator
    validates_with LEIValidator, field_name: :agent_lei, message: 'is invalid'
    validates :address, nested_model: Address, allow_nil: true
    validates :contact_details, nested_model: ContactDetails, allow_nil: true

    # @param _builder [Nokogiri::XML::Builder]
    # @param _profile [SEPA::Profile]
    # @abstract Override in subclasses to emit an `<Id>` block inside `<InitgPty>`.
    def initiating_party_id(_builder, _profile); end

    # @return [Array<String>] identifiers the caller set for `InitgPty/Id`
    # @abstract Override in subclasses that accept initiating party identifiers.
    def initiating_party_identifiers = [].freeze

    # Identifiers checked by the profile's {Rules}.
    # @abstract
    def references = {}.freeze

    protected

    def build_organisation_id(builder, identifier, profile, **options)
      builder.Id do
        builder.OrgId do
          build_org_bic_and_lei(builder, profile, options)
          if identifier
            builder.Othr do
              builder.Id(identifier)
              builder.SchmeNm { builder.Prtry(options[:scheme]) } if options[:scheme]
            end
          end
        end
      end
    end

    def build_org_bic_and_lei(builder, profile, options)
      builder.__send__(profile.features.org_bic_tag, options[:org_bic]) if options[:org_bic]
      builder.LEI(options[:lei]) if options[:lei]
    end
  end
end
