# frozen_string_literal: true

module SEPA
  module CharsetApplicable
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

    def freeze
      instance_variables.each { |name| instance_variable_get(name).freeze }
      super
    end

    private

    def each_nested_model
      instance_variables.each do |name|
        nested = instance_variable_get(name)
        yield name, nested if nested.respond_to?(:apply_charset)
      end
    end
  end
end
