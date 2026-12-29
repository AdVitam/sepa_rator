# frozen_string_literal: true

module SEPA
  # Validates nested ActiveModel objects and propagates their errors.
  # Usage: validates_with NestedModelValidator, attributes: :address, with: Address
  class NestedModelValidator < ActiveModel::EachValidator
    def validate_each(record, attribute, value)
      return if value.nil?
      return record.errors.add(attribute, "must be a #{options[:with]}, not #{value.class}") unless value.is_a?(options[:with])
      return if value.valid?

      value.errors.each { |error| record.errors.add(attribute, error.full_message) }
    end
  end
end
