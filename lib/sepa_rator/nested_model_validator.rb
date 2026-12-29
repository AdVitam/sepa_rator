# frozen_string_literal: true

# Validates nested ActiveModel objects and propagates their errors.
# Defined at root level so ActiveModel's const_get lookup finds it from any namespace.
# Usage: validates :address, nested_model: SEPA::Address
class NestedModelValidator < ActiveModel::EachValidator
  def validate_each(record, attribute, value)
    return if value.nil?
    return record.errors.add(attribute, "must be a #{options[:with]}, not #{value.class}") unless value.is_a?(options[:with])
    return if value.valid?

    value.errors.each { |error| record.errors.add(attribute, error.full_message) }
  end
end
