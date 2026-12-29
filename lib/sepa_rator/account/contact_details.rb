# frozen_string_literal: true

module SEPA
  class ContactDetails
    include ActiveModel::Model
    include CharsetApplicable
    include EntriesValidation
    extend Converter

    NAME_PREFIXES = %w[DOCT MADM MISS MIST MIKS].freeze
    PREFERRED_METHODS = %w[LETT MAIL PHON FAXX CELL ONLI].freeze

    convert :name, :phone_number, :mobile_number, :fax_number,
            :email_purpose, :job_title, :responsibility, :department, to: :text
    convert :name_prefix, :preferred_method, to: :code
    convert :email_address, :url_address, to: :verbatim
    # Array<Hash{channel_type:, id:}>
    convert :other_contacts, to: :nested

    # Limits of the most permissive schema (Contact13); the XSD enforces the stricter ones.
    validates_inclusion_of :name_prefix, in: NAME_PREFIXES, allow_nil: true
    validates_inclusion_of :preferred_method, in: PREFERRED_METHODS, allow_nil: true
    validates_length_of :phone_number, :mobile_number, :fax_number, maximum: 30
    validates_length_of :email_purpose, :job_title, :responsibility, maximum: 35
    validates_length_of :department, maximum: 70
    validates_length_of :name, maximum: 140
    validates_length_of :url_address, :email_address, maximum: 2048
    validate :validate_other_contacts

    def signature = [*XmlBuilder::CONTACT_DETAILS_FIELDS.map { |_tag, field| public_send(field) }, other_contacts, preferred_method]

    private

    def validate_other_contacts
      each_entry(:other_contacts, %i[channel_type id]) do |contact, label|
        next errors.add(:other_contacts, "#{label} must have :channel_type") unless contact[:channel_type]

        errors.add(:other_contacts, "#{label} channel_type exceeds 4 characters") if contact[:channel_type].to_s.length > 4
        errors.add(:other_contacts, "#{label} id exceeds 128 characters") if contact[:id].to_s.length > 128
      end
    end
  end
end
