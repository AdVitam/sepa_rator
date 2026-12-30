# frozen_string_literal: true

require 'sepa_rator/rules/base'
require 'sepa_rator/rules/belgian_reference'
require 'sepa_rator/rules/bic_only'
require 'sepa_rator/rules/payer_address'
require 'sepa_rator/rules/payment'
require 'sepa_rator/rules/postal_address'
require 'sepa_rator/rules/references'
require 'sepa_rator/rules/single_initiating_party'
require 'sepa_rator/rules/single_local_instrument'
require 'sepa_rator/rules/swiss'

module SEPA
  module Rules
    ANY_ADDRESS = PostalAddress.new(unstructured: true)
    TOWN_REQUIRED = PostalAddress.new(unstructured: false)

    # EPC rulebook; `*_WITH_TOWN` for communities that no longer take unstructured addresses.
    SEPA_TRANSFER = [Payment.new(Payment::SEPA_TRANSFER), BicOnly.new, References.new, ANY_ADDRESS].freeze
    SEPA_TRANSFER_WITH_TOWN = [Payment.new(Payment::SEPA_TRANSFER), BicOnly.new, References.new, TOWN_REQUIRED].freeze
    SEPA_COLLECTION = [Payment.new(Payment::SEPA_COLLECTION), BicOnly.new, References.new, PayerAddress.new, ANY_ADDRESS].freeze
    SEPA_COLLECTION_WITH_TOWN = [Payment.new(Payment::SEPA_COLLECTION), BicOnly.new, References.new, PayerAddress.new, TOWN_REQUIRED].freeze
  end
end
