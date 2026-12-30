# frozen_string_literal: true

module SEPA
  # ISO 7064 Mod 97-10 checksum used by IBAN, LEI, and Creditor Identifier
  def self.mod97_valid?(alphanumeric_string)
    numeric = alphanumeric_string.gsub(/[A-Z]/i) { |c| c.upcase.ord - 55 }
    numeric.to_i % 97 == 1
  end

  # Validates `FIELD`, or the `field_name:` option, with the `valid?` of the subclass.
  class FieldValidator < ActiveModel::Validator
    def validate(record)
      field_name = options[:field_name] || self.class::FIELD
      value = record.public_send(field_name)
      return if self.class.valid?(value)

      record.errors.add(field_name, :invalid, message: options[:message] || default_message(value))
    end

    private

    def default_message(_value) = nil
  end

  class IBANValidator < FieldValidator
    FIELD = :iban

    def self.valid_iban?(value)
      iban = Ibandit::IBAN.new(value.to_s)
      iban.valid? && value.to_s == iban.iban
    end

    def self.valid?(value) = valid_iban?(value)

    private

    def default_message(value)
      iban = Ibandit::IBAN.new(value.to_s)
      return 'is invalid (must be uppercase with no spaces)' if iban.valid?

      details = iban.errors.map { |key, msg| "#{key} #{msg}" }.join(', ')
      details.empty? ? 'is invalid' : "is invalid (#{details})"
    end
  end

  class BICValidator < FieldValidator
    FIELD = :bic
    # BICFIDec2014Identifier, a superset of the AnyBICIdentifier of older schemas
    REGEX = /\A[A-Z0-9]{4}[A-Z]{2}[A-Z0-9]{2}([A-Z0-9]{3})?\z/

    def self.valid?(value) = value.nil? || value.to_s.match?(REGEX)
  end

  class CreditorIdentifierValidator < FieldValidator
    FIELD = :creditor_identifier
    REGEX = %r{\A
      [a-zA-Z]{2}                 # ISO country code
      [0-9]{2}                    # Check digits
      [A-Za-z0-9]{3}              # Creditor business code
      [A-Za-z0-9+?/:().,'-]{1,28} # National identifier
    \z}x

    def self.valid?(creditor_identifier)
      return false unless creditor_identifier.to_s.match?(REGEX)

      # In Germany, the identifier has to be exactly 18 chars long
      return false if creditor_identifier[0..1].match?(/DE/i) && creditor_identifier.length != 18

      # The checksum skips the business code and the punctuation of the national identifier.
      SEPA.mod97_valid?(creditor_identifier[7..].gsub(/[^A-Za-z0-9]/, '') + creditor_identifier[0..3])
    end
  end

  class MandateIdentifierValidator < FieldValidator
    FIELD = :mandate_id
    REGEX = %r{\A[A-Za-z0-9 +?/:().,'-]{1,35}\z}

    def self.valid?(value) = value.to_s.match?(REGEX)
  end

  class LEIValidator < FieldValidator
    FIELD = :lei
    # LEIIdentifier (ISO 17442): 18 alphanumeric + 2 check digits
    REGEX = /\A[A-Z0-9]{18}[0-9]{2}\z/

    def self.valid?(value) = value.nil? || (value.to_s.match?(REGEX) && SEPA.mod97_valid?(value.to_s))
  end

  # For arrays of hashes, whose unknown keys would be silently lost.
  module EntriesValidation
    private

    def each_entry(attribute, keys, entries: public_send(attribute), name: nil)
      return if entries.nil?
      return errors.add(attribute, "#{"#{name}s " if name}must be an Array") unless entries.is_a?(Array)

      entries.each_with_index do |entry, index|
        label = "#{name || 'entry'} #{index}"
        yield entry, label if known_entry?(attribute, entry, keys, label) && block_given?
      end
    end

    def known_entry?(attribute, entry, keys, label)
      if !entry.is_a?(Hash)
        errors.add(attribute, "#{label} must be a Hash")
      elsif (unknown = entry.keys - keys).any?
        errors.add(attribute, "#{label} has unknown keys: #{unknown.join(', ')}")
      else
        return true
      end
      false
    end
  end
end
