# frozen_string_literal: true

require 'spec_helper'

# The models leave these limits to the XSD, some of them depend on the version:
# [widest value a profile writes, *values every profile refuses]
module SchemaLimits
  def self.length(maximum) = ['1' * maximum, '1' * (maximum + 1)]
  def self.phone = ["+33-#{'1' * 30}", "+33-#{'1' * 31}", '+33123456789']

  def self.reporting(field, *values) = { "reporting #{field}" => values.map { |value| [{ indicator: 'CRED', field => value }] } }
  def self.detail(field, *values) = { "detail #{field}" => values.map { |value| [{ indicator: 'CRED', details: [{ field => value }] }] } }

  ADDRESS = {
    **%i[building_number post_code post_box unit_number].to_h { |field| [field, length(16)] },
    country_sub_division: length(35),
    **%i[address_line1 address_line2 department sub_department floor room].to_h { |field| [field, length(70)] },
    **%i[street_name building_name town_name town_location_name district_name care_of].to_h { |field| [field, length(140)] },
    country_code: %w[FR fr FRA]
  }.freeze

  CONTACT_DETAILS = {
    name_prefix: ['MIKS', 'MR', ''],
    name: length(140),
    **%i[phone_number mobile_number fax_number].to_h { |field| [field, phone] },
    **%i[url_address email_address].to_h { |field| [field, length(2048)] },
    **%i[email_purpose job_title responsibility].to_h { |field| [field, length(35)] },
    department: length(70),
    other_contacts: [[{ channel_type: 'ABCD', id: '1' * 128 }], [{ channel_type: 'ABCD', id: '1' * 129 }], [{ channel_type: 'ABCDE' }], [{ id: '1' }]],
    preferred_method: ['ONLI', 'SMS', '']
  }.freeze

  ACCOUNT = { initiating_party_identifier: length(256), debtor_identifier: length(256) }.freeze

  INSTRUCTIONS = { instruction_info: length(140).map { |text| [{ instruction_info: text }] } }.freeze

  REGULATORY_REPORTINGS = {
    **reporting(:indicator, 'BOTH', 'XXXX'),
    **reporting(:authority, *length(140).map { |name| { name: name } }, { country: 'fr' }),
    **detail(:type, *length(35)),
    **detail(:type_proprietary, *length(35)),
    **detail(:country, 'FR', 'fr', 'FRA'),
    **detail(:code, *length(10)),
    **detail(:information, *length(35)),
    **detail(:amount, { value: 1, currency: 'EUR' }, { value: 1, currency: 'EU' }, { value: 1 }),
    'entries' => [10, 11].map { |size| Array.new(size) { { indicator: 'CRED' } } }
  }.freeze

  BUILDERS = {
    credit_transfer: {
      'address' => [ADDRESS, ->(field, value) { { transaction: { creditor_address: address(field, value) } } }],
      'contact' => [CONTACT_DETAILS, ->(field, value) { { transaction: { creditor_contact_details: SEPA::ContactDetails.new(field => value) } } }],
      'account' => [ACCOUNT, ->(field, value) { { account: { field => value } } }],
      'creditor agent' => [INSTRUCTIONS, ->(_field, value) { { transaction: { instructions_for_creditor_agent: value } } }],
      'regulatory' => [REGULATORY_REPORTINGS, ->(_field, value) { { transaction: { regulatory_reportings: value } } }]
    },
    direct_debit: {
      'address' => [ADDRESS, ->(field, value) { { transaction: { debtor_address: address(field, value) } } }],
      'contact' => [CONTACT_DETAILS, ->(field, value) { { transaction: { debtor_contact_details: SEPA::ContactDetails.new(field => value) } } }]
    }
  }.freeze

  def self.address(field, value) = SEPA::Address.new(town_name: 'Paris', country_code: 'FR', field => value)
end

RSpec.describe SEPA::SchemaValidation do
  def written?(profile, account: {}, transaction: {})
    message = if profile.family == :direct_debit
                build_dd(profile, account) { |sdd| sdd.add_transaction(direct_debit_transaction(transaction)) }
              else
                build_ct(profile, account) { |sct| sct.add_transaction(credit_transfer_transaction(transaction)) }
              end
    message.to_xml
    true
  rescue SEPA::SchemaValidationError
    false
  end

  SchemaLimits::BUILDERS.each do |family, builders|
    builders.each do |subject, (limits, builder)|
      limits.each do |field, (widest, *refused)|
        it "refuses an invalid #{subject} #{field} in every #{family} profile" do
          writers = ->(value) { builtin_profiles(family).select { |profile| written?(profile, **builder.call(field, value)) }.map(&:id) }

          expect(writers.call(widest)).not_to be_empty
          refused.each { |value| expect(writers.call(value)).to be_empty, value.inspect }
        end
      end
    end
  end
end
