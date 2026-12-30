# frozen_string_literal: true

module SEPA
  class Address
    include ActiveModel::Model
    include CharsetApplicable
    extend Converter

    FIELDS = XmlBuilder::POSTAL_ADDRESS_FIELDS.map(&:last).freeze
    LINES = %i[address_line1 address_line2].freeze
    STRUCTURED_FIELDS = (FIELDS - LINES - [:country_code]).freeze
    private_constant :LINES, :STRUCTURED_FIELDS

    convert :country_code, to: :code
    convert(*FIELDS - [:country_code], to: :text)

    validates_presence_of :country_code

    # Address lines only, with the country.
    def unstructured?
      LINES.any? { |field| public_send(field) } && STRUCTURED_FIELDS.none? { |field| public_send(field) }
    end
  end
end
