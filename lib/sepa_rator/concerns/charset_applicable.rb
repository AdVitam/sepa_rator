# frozen_string_literal: true

module SEPA
  module CharsetApplicable
    FREEZABLE = [String, Array, Hash, CharsetApplicable].freeze
    private_constant :FREEZABLE

    def self.included(model)
      super
      model.validate :validate_text_survives_charset
    end

    def apply_charset(charset)
      self.class.charset_attributes.each do |attribute, kind|
        name = :"@#{attribute}"
        value = instance_variable_get(name)
        next if value.nil?

        value = kind == :nested ? Converter.nested_charset(value, attribute, charset) : charset.public_send(kind, value)
        instance_variable_set(name, value)
      end
      each_nested_model { |_name, nested| nested.apply_charset(charset) }
      self
    end

    # Conversion and freezing must never reach the caller's objects.
    def detach_nested_models
      each_nested_model { |name, nested| instance_variable_set(name, nested.dup.detach_nested_models) }
      self
    end

    # Leaves out the validation state of ActiveModel, which a copy shares with its original.
    def freeze
      instance_variables.each do |name|
        value = instance_variable_get(name)
        value.freeze if FREEZABLE.any? { |type| value.is_a?(type) }
      end
      super
    end

    private

    # Setters turn a blank value into nil: only the character set can leave an empty text.
    def validate_text_survives_charset
      self.class.charset_attributes.each_key do |attribute|
        errors.add(attribute, 'has no character the profile accepts') if emptied?(public_send(attribute))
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
