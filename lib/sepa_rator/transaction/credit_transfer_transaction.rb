# frozen_string_literal: true

module SEPA
  class CreditTransferTransaction < Transaction
    include RegulatoryReportingValidator

    FREQUENCY_CODES = %w[YEAR MNTH QURT MIAN WEEK DAIL ADHO INDA FRTN].freeze

    attr_accessor :creditor_contact_details, :creditor_address

    convert :service_level, :local_instrument, :category_purpose, to: :code
    # National bank code (`ClrSysMmbId`), an alternative to the BIC.
    convert :clearing_id, to: :code
    # Batch level, pain.001.001.09 and above.
    convert :debtor_agent_instruction, to: :text
    # Transaction level; the code (ExternalDebtorAgentInstruction1Code) is v13 only.
    convert :instruction_for_debtor_agent, to: :text
    convert :instruction_for_debtor_agent_code, to: :code
    # Array<Hash{code:, instruction_info:}>
    convert :instructions_for_creditor_agent, to: :nested
    # Array<Hash{indicator:, authority:, details:[…]}>
    convert :regulatory_reportings, to: :nested
    # CreditTransferMandateData1, v13 only.
    convert :credit_transfer_mandate_id, to: :identifier
    convert :credit_transfer_mandate_date_of_signature, to: :date
    convert :credit_transfer_mandate_frequency, to: :code

    validates_inclusion_of :service_level, in: %w[SEPA URGP], allow_nil: true
    validates_inclusion_of :credit_transfer_mandate_frequency, in: FREQUENCY_CODES, allow_nil: true
    validates_length_of :category_purpose, :instruction_for_debtor_agent_code, within: 1..4, allow_nil: true
    validates_length_of :local_instrument, :clearing_id, within: 1..35, allow_nil: true
    validates_length_of :credit_transfer_mandate_id, maximum: 35
    validates_length_of :debtor_agent_instruction, :instruction_for_debtor_agent, maximum: 140
    validates_with NestedModelValidator, attributes: :creditor_address, with: Address
    validates_with NestedModelValidator, attributes: :creditor_contact_details, with: ContactDetails
    validate :validate_instructions_for_creditor_agent
    validate :validate_regulatory_reportings

    validates_each :credit_transfer_mandate_date_of_signature, allow_nil: true do |record, attribute, date|
      record.errors.add(attribute, 'is not a date') unless date.is_a?(Date)
    end

    # EUR transfers default to SvcLvl SEPA; an explicit `service_level: nil` is kept.
    def initialize(attributes = {})
      super
      self.service_level = 'SEPA' if currency == 'EUR' && !instance_variable_defined?(:@service_level)
    end

    def credit_transfer_mandate?
      credit_transfer_mandate_id || credit_transfer_mandate_date_of_signature || credit_transfer_mandate_frequency
    end

    def references = { **super, credit_transfer_mandate_id: credit_transfer_mandate_id }

    def postal_addresses = { creditor_address: creditor_address }

    private

    def validate_instructions_for_creditor_agent
      each_entry(:instructions_for_creditor_agent, %i[code instruction_info]) do |instruction, label|
        next unless instruction[:instruction_info].to_s.length > 140

        errors.add(:instructions_for_creditor_agent, "#{label} instruction_info must be 1-140 characters")
      end
    end
  end
end
