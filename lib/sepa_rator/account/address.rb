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

    # Limits of the most permissive schema (PostalAddress27); the XSD enforces the stricter ones.
    validates_format_of :country_code, with: /\A[A-Z]{2}\z/
    validates_length_of :building_number, :post_code, :post_box, :unit_number, maximum: 16
    validates_length_of :country_sub_division, maximum: 35
    validates_length_of :address_line1, :address_line2, :department, :sub_department, :floor, :room, maximum: 70
    validates_length_of :street_name, :building_name, :town_name, :town_location_name, :district_name, :care_of, maximum: 140

    # Address lines only, with the country.
    def unstructured?
      LINES.any? { |field| public_send(field) } && STRUCTURED_FIELDS.none? { |field| public_send(field) }
    end
  end
end
