# frozen_string_literal: true

module SEPA
  module CharsetApplicable
    def self.included(model)
      super
      model.validate :validate_text_survives_charset
    end

    def apply_charset(charset)
      each_charset_attribute do |attribute, kind|
        name = :"@#{attribute}"
        value = instance_variable_get(name)
        next if value.nil?

        value = kind == :nested ? Converter.nested_charset(value, charset) : charset.public_send(kind, value)
        instance_variable_set(name, value)
      end
      each_nested_model { |_name, nested| nested.apply_charset(charset) }
      self
    end

    # Conversion and freezing must never reach the caller's objects. The copies already made are kept:
    # the caller can hold one, read from the account.
    def detach_nested_models(copies = {}.compare_by_identity)
      each_nested_model do |name, nested|
        next if copies.key?(nested)

        copy = nested.dup.detach_nested_models(copies)
        copies[copy] = true
        instance_variable_set(name, copy)
      end
      self
    end

    # Two models with the same signature serialise identically.
    def signature
      nested_signatures = {}
      each_nested_model { |name, nested| nested_signatures[name] = nested.signature }
      [self.class.converted_attributes.keys.map { |attribute| public_send(attribute) }, nested_signatures]
    end

    # Leaves out the validation state of ActiveModel, which a copy shares with its original.
    def freeze
      errors
      each_nested_model { |_name, nested| nested.freeze }
      super
    end

    # ActiveModel 7 writes the validation context on the model itself.
    def valid?(context = nil)
      return super unless frozen?

      copy = dup
      copy.valid?(context).tap { errors.copy!(copy.errors) }
    end
    alias validate valid?

    private

    def validate_text_survives_charset
      each_charset_attribute do |attribute, _kind|
        errors.add(attribute, 'is empty or has no character the profile accepts') if emptied?(public_send(attribute))
      end
    end

    def each_charset_attribute
      self.class.converted_attributes.each do |attribute, kind|
        yield attribute, kind if Converter::CHARSET_KINDS.include?(kind)
      end
    end

    def emptied?(value)
      case value
      when String then value.empty?
      when Array then value.any? { |entry| emptied?(entry) }
      when Hash then value.each_value.any? { |entry| emptied?(entry) }
      end
    end

    def each_nested_model
      instance_variables.each do |name|
        nested = instance_variable_get(name)
        yield name, nested if nested.respond_to?(:apply_charset)
      end
    end
  end
end
