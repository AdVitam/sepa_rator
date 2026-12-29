# frozen_string_literal: true

module SEPA
  class Transaction
    include ActiveModel::Model
    include CharsetApplicable
    extend Converter

    CHARGE_BEARERS = %w[DEBT CRED SHAR SLEV].freeze
    UETR_REGEX = /\A[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}\z/

    attr_accessor :batch_booking

    convert :name, :remittance_information, :structured_remittance_issuer,
            :ultimate_debtor_name, :ultimate_creditor_name, to: :text
    convert :instruction, :reference, :structured_remittance_information, to: :identifier
    convert :iban, :bic, :agent_lei, :currency, :uetr, :instruction_priority, :charge_bearer,
            :purpose_code, :structured_remittance_reference_type, to: :code
    convert :amount, to: :decimal
    convert :requested_date, to: :date
    convert :additional_remittance_information, to: :nested

    validates_length_of :name, within: 1..70
    validates_length_of :structured_remittance_reference_type, :purpose_code, within: 1..4, allow_nil: true
    validates_length_of :instruction, :reference, :structured_remittance_information, :structured_remittance_issuer, maximum: 35
    validates_length_of :ultimate_debtor_name, :ultimate_creditor_name, maximum: 70
    validates_length_of :remittance_information, maximum: 140
    validates_format_of :currency, with: /\A[A-Z]{3}\z/
    validates_format_of :uetr, with: UETR_REGEX, allow_nil: true
    # `scor` would pass for a proprietary type.
    validates_format_of :structured_remittance_reference_type, without: /[a-z]/, message: 'must be uppercase', allow_nil: true
    validates_inclusion_of :instruction_priority, in: %w[HIGH NORM], allow_nil: true
    validates_inclusion_of :charge_bearer, in: CHARGE_BEARERS, allow_nil: true
    validates_inclusion_of :batch_booking, in: [true, false]
    validates_numericality_of :amount, greater_than: 0
    validates_presence_of :structured_remittance_information, if: -> { structured_remittance_reference_type || structured_remittance_issuer }
    validates_with BICValidator, message: 'is invalid'
    validates_with IBANValidator
    validates_with LEIValidator, field_name: :agent_lei, message: 'is invalid'
    validate :validate_requested_date
    validate :validate_additional_remittance_information

    validate do
      if remittance_information && (structured_remittance_information || additional_remittance_information)
        errors.add(:base, 'remittance_information and structured remittance fields are mutually exclusive')
      end
    end

    def initialize(attributes = {})
      super
      self.requested_date ||= earliest_requested_date
      self.batch_booking = true if batch_booking.nil?
      self.currency ||= 'EUR'
    end

    def reference = @reference || 'NOTPROVIDED'

    # Identifiers and addresses checked by the profile's {Rules}.
    def references = { instruction: instruction, reference: reference }

    # @abstract
    def postal_addresses = {}.freeze

    private

    def earliest_requested_date = Date.current

    # Does not check the TARGET calendar (weekends, holidays).
    def validate_requested_date
      if !requested_date.is_a?(Date)
        errors.add(:requested_date, 'is not a date')
      elsif requested_date < earliest_requested_date
        errors.add(:requested_date, "must be greater or equal to #{earliest_requested_date}, or nil")
      end
    end

    def validate_additional_remittance_information
      lines = additional_remittance_information
      return if lines.nil?
      return errors.add(:additional_remittance_information, 'must be an Array with at most 3 items') unless lines.is_a?(Array) && lines.length <= 3

      lines.each_with_index do |line, index|
        errors.add(:additional_remittance_information, "entry #{index} must be a String of at most 140 characters") unless line.is_a?(String) && line.length <= 140
      end
    end
  end
end
