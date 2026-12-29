# frozen_string_literal: true

module SEPA
  class DirectDebitTransaction < Transaction
    SEQUENCE_TYPES = %w[FRST OOFF RCUR FNAL RPRE].freeze
    LOCAL_INSTRUMENTS = %w[CORE COR1 B2B].freeze

    attr_accessor :creditor_account, :debtor_address, :debtor_contact_details,
                  :same_mandate_new_debtor_agent,
                  # Former name and/or identifier of the creditor, not a full account.
                  :original_creditor_account

    convert :mandate_id, :original_mandate_id, :original_debtor_account, :local_instrument, :sequence_type, to: :code
    convert :mandate_date_of_signature, to: :date

    validates_with MandateIdentifierValidator, message: 'is invalid'
    validates_with MandateIdentifierValidator, field_name: :original_mandate_id, message: 'is invalid', if: :original_mandate_id
    validates_with IBANValidator, field_name: :original_debtor_account, message: 'is not a valid IBAN', if: :original_debtor_account
    validates_presence_of :mandate_date_of_signature
    validates_inclusion_of :local_instrument, in: LOCAL_INSTRUMENTS
    validates_inclusion_of :sequence_type, in: SEQUENCE_TYPES
    validates_inclusion_of :same_mandate_new_debtor_agent, in: [true, false], allow_nil: true
    validates :debtor_address, :debtor_contact_details, :creditor_account, nested_model: true, allow_nil: true

    validates_each :mandate_date_of_signature, allow_nil: true do |record, attribute, date|
      if !date.is_a?(Date)
        record.errors.add(attribute, 'is not a date')
      elsif date > Date.current
        record.errors.add(attribute, 'is in the future')
      end
    end

    validates_each :creditor_account, allow_nil: true do |record, attribute, account|
      record.errors.add(attribute, 'initiating_party_* is ignored: set it on the message account instead') if account.initiating_party_identifiers.any?
    end

    validates_each :original_creditor_account, allow_nil: true do |record, attribute, account|
      identifier = account.creditor_identifier
      record.errors.add(attribute, 'must have a name or a creditor_identifier') unless account.name || identifier
      record.errors.add(attribute, 'creditor_identifier is invalid') if identifier && !CreditorIdentifierValidator.valid?(identifier)
    end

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
      return super unless creditor_account

      super.merge(creditor_account.references.transform_keys { |field| "creditor_account.#{field}" })
    end

    def postal_addresses = { debtor_address: debtor_address, 'creditor_account.address' => creditor_account&.address }

    private

    def earliest_requested_date = Date.current.next
  end
end
