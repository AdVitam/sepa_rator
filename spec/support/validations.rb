# frozen_string_literal: true

# Included into ActiveModel::Validations via RSpec before(:suite) in spec_helper.rb.
module SEPA
  module TestValidationHelpers
    def errors_on(attribute, options = {})
      valid_args = [options[:context]].compact
      valid?(*valid_args)

      [errors[attribute]].flatten.compact
    end

    alias error_on errors_on
  end
end
