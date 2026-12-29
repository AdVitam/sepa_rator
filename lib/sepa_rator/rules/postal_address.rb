# frozen_string_literal: true

module SEPA
  module Rules
    # Structured and hybrid addresses need a town. `unstructured: true` also
    # accepts a country with address lines only.
    class PostalAddress < Base
      def initialize(unstructured:)
        super()
        @unstructured = unstructured
        freeze
      end

      def validate(record, profile)
        record.postal_addresses.each do |label, address|
          next if address.nil? || address.town_name
          next if @unstructured && address.unstructured?

          reject!(profile, "#{label} must include town_name")
        end
      end
    end
  end
end
