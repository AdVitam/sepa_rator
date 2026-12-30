# frozen_string_literal: true

module SEPA
  class DirectDebitTransaction < Transaction
    SEQUENCE_TYPES = %w[FRST OOFF RCUR FNAL RPRE].freeze
    LOCAL_INSTRUMENTS = %w[CORE COR1 B2B].freeze
    # What `OrgnlCdtrSchmeId` has room for, and what it does not.
    ORIGINAL_CREDITOR_FIELDS = %i[name address creditor_identifier contact_details].freeze
    UNUSED_ORIGINAL_FIELDS = (CreditorAccount.converted_attributes.keys - ORIGINAL_CREDITOR_FIELDS).freeze
    private_constant :ORIGINAL_CREDITOR_FIELDS, :UNUSED_ORIGINAL_FIELDS

    attr_accessor :creditor_account, :debtor_address, :debtor_contact_details,
                  :same_mandate_new_debtor_agent,
                  # Former name and/or identifier of the creditor, not a full account.
                  :original_creditor_account

    convert :mandate_id, :original_mandate_id, :original_debtor_account, :local_instrument, :sequence_type,
            :electronic_signature, to: :code
    convert :mandate_date_of_signature, to: :date

    validates_with MandateIdentifierValidator, message: 'is invalid'
    validates_with MandateIdentifierValidator, field_name: :original_mandate_id, message: 'is invalid', if: :original_mandate_id
    validates_with IBANValidator, field_name: :original_debtor_account, message: 'is not a valid IBAN', if: :original_debtor_account
    validates_presence_of :mandate_date_of_signature
    validates_length_of :electronic_signature, within: 1..1025, allow_nil: true
    validates_inclusion_of :local_instrument, in: LOCAL_INSTRUMENTS
    validates_inclusion_of :sequence_type, in: SEQUENCE_TYPES
    validates_inclusion_of :same_mandate_new_debtor_agent, in: [true, false], allow_nil: true
    validates_with NestedModelValidator, attributes: :debtor_address, with: Address
    validates_with NestedModelValidator, attributes: :debtor_contact_details, with: ContactDetails
    validates_with NestedModelValidator, attributes: :creditor_account, with: CreditorAccount

    validates_each :mandate_date_of_signature, allow_nil: true do |record, attribute, date|
      if !date.is_a?(Date)
        record.errors.add(attribute, 'is not a date')
      elsif date > Date.current
        record.errors.add(attribute, 'is in the future')
      end
    end

    validates_each :original_creditor_account, allow_nil: true do |record, attribute, account|
      record.errors.add(attribute, 'must be a SEPA::CreditorAccount') unless account.is_a?(CreditorAccount)
    end

    validate :validate_creditor_account, if: -> { creditor_account.is_a?(CreditorAccount) }
    validate :validate_original_creditor_account, if: -> { original_creditor_account.is_a?(CreditorAccount) }

    validate do
      errors.add(:same_mandate_new_debtor_agent, 'cannot be combined with original_debtor_account') if original_debtor_account && same_mandate_new_debtor_agent
    end

    def initialize(attributes = {})
      super
      self.local_instrument ||= 'CORE'
      self.sequence_type ||= 'OOFF'

      return unless local_instrument == 'COR1'

      warn '[SEPA] COR1 local instrument is deprecated since November 2017. Use CORE instead.'
    end

    def amendment_informations?
      original_mandate_id || original_debtor_account || same_mandate_new_debtor_agent || original_creditor_account
    end

    def references
      {
        **super,
        mandate_id: mandate_id,
        original_mandate_id: original_mandate_id,
        'creditor_account.creditor_identifier' => creditor_account&.creditor_identifier,
        'original_creditor_account.creditor_identifier' => original_creditor_account&.creditor_identifier
      }
    end

    def postal_addresses
      {
        debtor_address: debtor_address,
        'creditor_account.address' => creditor_account&.address,
        'original_creditor_account.address' => original_creditor_account&.address
      }
    end

    private

    def earliest_requested_date = Date.current.next

    def validate_creditor_account
      return if creditor_account.initiating_party_identifiers.empty?

      errors.add(:creditor_account, 'initiating_party_* is ignored: set it on the message account instead')
    end

    def validate_original_creditor_account
      original = original_creditor_account
      unused = UNUSED_ORIGINAL_FIELDS.select { |field| original.public_send(field) }

      errors.add(:original_creditor_account, "cannot hold #{unused.join(', ')}") if unused.any?
      errors.add(:original_creditor_account, 'must have a name or a creditor_identifier') unless original.name || original.creditor_identifier

      original.valid?
      ORIGINAL_CREDITOR_FIELDS.select { |field| original.public_send(field) }.each do |field|
        original.errors.full_messages_for(field).each { |message| errors.add(:original_creditor_account, message) }
      end
    end
  end
end
