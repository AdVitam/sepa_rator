# frozen_string_literal: true

require 'spec_helper'
require 'yaml'

module SerialisationContract
  # field => [value, markers expected in the XML]; lists have two entries, for the second not to be lost
  ACCOUNT = {
    agent_lei: [SEPA::TestData::LEI, "<LEI>#{SEPA::TestData::LEI}</LEI>"],
    clearing_id: ['99001', '<MmbId>99001</MmbId>'],
    initiating_party_lei: [SEPA::TestData::LEI, "<LEI>#{SEPA::TestData::LEI}</LEI>"],
    initiating_party_bic: ['INITDEFFXXX', '>INITDEFFXXX<'],
    contact_details: [SEPA::ContactDetails.new(name: 'Contact Marker'), '<Nm>Contact Marker</Nm>'],
    address: [SEPA::Address.new(country_code: 'AT', town_name: 'Town Marker'), '<TwnNm>Town Marker</TwnNm>']
  }.freeze
  DEBTOR_ACCOUNT = ACCOUNT.merge(
    initiating_party_identifier: %w[INITIATORMARKER <Id>INITIATORMARKER</Id>],
    initiating_party_scheme: %w[SCHEMEMARKER <Prtry>SCHEMEMARKER</Prtry>],
    debtor_identifier: %w[DEBTORMARKER <Id>DEBTORMARKER</Id>],
    debtor_identifier_scheme: %w[DEBTORSCHEME <Prtry>DEBTORSCHEME</Prtry>]
  ).freeze
  TRANSACTION = {
    agent_lei: [SEPA::TestData::LEI, "<LEI>#{SEPA::TestData::LEI}</LEI>"],
    instruction: %w[INSTRMARKER <InstrId>INSTRMARKER</InstrId>],
    requested_date: [Date.new(2999, 12, 30), '2999-12-30</'],
    batch_booking: [false, '<BtchBookg>false</BtchBookg>'],
    instruction_priority: %w[HIGH <InstrPrty>HIGH</InstrPrty>],
    purpose_code: %w[SALA <Purp>],
    uetr: ['550e8400-e29b-41d4-a716-446655440000', '<UETR>550e8400'],
    ultimate_debtor_name: ['Ultimate Debtor', '<Nm>Ultimate Debtor</Nm>'],
    ultimate_creditor_name: ['Ultimate Creditor', '<Nm>Ultimate Creditor</Nm>'],
    structured_remittance_information: %w[RF18539007547034 <Ref>RF18539007547034</Ref>],
    structured_remittance_reference_type: %w[RADM <Cd>RADM</Cd>],
    structured_remittance_issuer: %w[ISSUERMARKER <Issr>ISSUERMARKER</Issr>],
    additional_remittance_information: [['Extra Marker', 'Extra Other'], '<AddtlRmtInf>Extra Marker</AddtlRmtInf>', '<AddtlRmtInf>Extra Other</AddtlRmtInf>'],
    charge_bearer: %w[SHAR <ChrgBr>SHAR</ChrgBr>],
    currency: %w[CHF Ccy="CHF"]
  }.freeze
  CREDIT_TRANSFER = TRANSACTION.merge(
    service_level: %w[URGP <Cd>URGP</Cd>],
    local_instrument: %w[INST <Cd>INST</Cd>],
    category_purpose: %w[SALA <CtgyPurp>],
    clearing_id: ['99001', '<MmbId>99001</MmbId>'],
    debtor_agent_instruction: ['Batch Marker', 'Batch Marker</InstrForDbtrAgt>'],
    instruction_for_debtor_agent: ['Agent Marker', 'Agent Marker</Instr'],
    instruction_for_debtor_agent_code: %w[ABCD <Cd>ABCD</Cd>],
    instructions_for_creditor_agent: [[{ code: 'HOLD', instruction_info: 'Info Marker' }, { code: 'PHOB', instruction_info: 'Info Other' }],
                                      '<InstrInf>Info Marker</InstrInf>', '<InstrInf>Info Other</InstrInf>'],
    regulatory_reportings: [[{ indicator: 'CRED', details: [{ information: %w[INF1 INF2], amount: { value: 12, currency: 'USD' } }, { information: %w[INF3] }] },
                             { indicator: 'CRED', details: [{ information: %w[INF4] }] }],
                            '<Inf>INF1</Inf>', '<Inf>INF2</Inf>', '<Inf>INF3</Inf>', '<Inf>INF4</Inf>', '<Amt Ccy="USD">12.00</Amt>'],
    credit_transfer_mandate_id: %w[MANDATEMARKER <MndtId>MANDATEMARKER</MndtId>],
    credit_transfer_mandate_date_of_signature: [Date.new(2020, 2, 29), '<DtOfSgntr>2020-02-29</DtOfSgntr>'],
    credit_transfer_mandate_frequency: %w[MNTH <Tp>MNTH</Tp>],
    creditor_contact_details: [SEPA::ContactDetails.new(name: 'Contact Marker'), '<Nm>Contact Marker</Nm>'],
    creditor_address: [SEPA::Address.new(country_code: 'AT', town_name: 'Town Marker'), '<TwnNm>Town Marker</TwnNm>']
  ).freeze
  DIRECT_DEBIT = TRANSACTION.merge(
    local_instrument: %w[B2B <Cd>B2B</Cd>],
    mandate_date_of_signature: [Date.new(2020, 2, 29), '<DtOfSgntr>2020-02-29</DtOfSgntr>'],
    electronic_signature: %w[SIGNATUREMARKER <ElctrncSgntr>SIGNATUREMARKER</ElctrncSgntr>],
    sequence_type: %w[RCUR <SeqTp>RCUR</SeqTp>],
    original_mandate_id: %w[OLDMANDATE <OrgnlMndtId>OLDMANDATE</OrgnlMndtId>],
    original_debtor_account: %w[NL08RABO0135742099 <IBAN>NL08RABO0135742099</IBAN>],
    same_mandate_new_debtor_agent: [true, '<Id>SMNDA</Id>'],
    original_creditor_account: [SEPA::CreditorAccount.new(name: 'Former Creditor'), '<Nm>Former Creditor</Nm>'],
    creditor_account: [SEPA::CreditorAccount.new(name: 'Other Creditor', bic: 'RABONL2U', iban: 'NL08RABO0135742099',
                                                 creditor_identifier: 'NL53ZZZ091734220000'), '<Nm>Other Creditor</Nm>'],
    debtor_contact_details: [SEPA::ContactDetails.new(name: 'Contact Marker'), '<Nm>Contact Marker</Nm>'],
    debtor_address: [SEPA::Address.new(country_code: 'AT', town_name: 'Town Marker'), '<TwnNm>Town Marker</TwnNm>']
  ).freeze
  MESSAGE = {
    initiation_source_name: ['Source Marker', '<Nm>Source Marker</Nm>'],
    initiation_source_provider: ['Provider Marker', '<Prvdr>Provider Marker</Prvdr>']
  }.freeze
  SCENARIOS = {
    credit_transfer: { message: MESSAGE, account: DEBTOR_ACCOUNT, transaction: CREDIT_TRANSFER },
    direct_debit: { message: MESSAGE, account: ACCOUNT, transaction: DIRECT_DEBIT }
  }.freeze

  OTHER_CREDITOR = { creditor_account: DIRECT_DEBIT[:creditor_account].first }.freeze

  # Fields that exclude each other, in some profiles at least.
  ALTERNATIVES = {
    credit_transfer: %i[local_instrument currency],
    direct_debit: %i[original_debtor_account same_mandate_new_debtor_agent]
  }.freeze

  # Fields that only make sense with another one.
  COMPANIONS = {
    initiation_source_provider: { initiation_source_name: 'Source' },
    initiating_party_scheme: { initiating_party_identifier: 'INITIATOR' },
    debtor_identifier_scheme: { debtor_identifier: 'DEBTOR' },
    structured_remittance_reference_type: { structured_remittance_information: 'RF18539007547034' },
    structured_remittance_issuer: { structured_remittance_information: 'RF18539007547034' },
    credit_transfer_mandate_frequency: { credit_transfer_mandate_id: 'MANDATE' },
    credit_transfer_mandate_date_of_signature: { credit_transfer_mandate_id: 'MANDATE' }
  }.freeze

  # "profile" => { "account" => ["field"] }
  REFUSED = YAML.load_file('spec/examples/refused_fields.yml').each_with_object({}) do |(ids, targets), refused|
    ids.split.each { |id| refused[id] = targets.transform_values(&:split) }
  end.freeze
end

# For every profile, a field is either written to XSD-valid XML or rejected
# with an error: it is never silently dropped.
RSpec.describe SEPA::ProfileRegistry do
  def profiles(family)
    SEPA::ProfileRegistry.all.select { |profile| profile.family == family && profile.id.match?(/\A(iso|epc|cfonb|es|be|gb|at|dk|sps)\./) }
  end

  def outcome(profile, target, attributes, *markers, transaction: {})
    attributes = { remittance_information: nil, **attributes } if attributes.keys.grep(/remittance/).any?
    options = { message: {}, account: {}, transaction: transaction, target => attributes }
    subject = if profile.family == :direct_debit
                build_dd(profile, options[:account]) { |sdd| sdd.add_transaction(direct_debit_transaction(options[:transaction])) }
              else
                build_ct(profile, options[:account]) { |sct| sct.add_transaction(credit_transfer_transaction(options[:transaction])) }
              end
    options[:message].each { |field, value| subject.public_send(:"#{field}=", value) }
    xml = subject.to_xml
    markers.all? { |marker| xml.include?(marker) } ? :written : :lost
  rescue SEPA::ValidationError, SEPA::SchemaValidationError
    :rejected
  end

  SerialisationContract::SCENARIOS.each do |family, targets|
    targets.each do |target, fields|
      fields.each do |field, (value, *markers)|
        it "writes or rejects #{family} #{target}.#{field} in every profile" do
          attributes = { **SerialisationContract::COMPANIONS.fetch(field, {}), field => value }
          outcomes = profiles(family).group_by { |profile| outcome(profile, target, attributes, *markers) }

          refused = profiles(family).select { |profile| SerialisationContract::REFUSED.dig(profile.id, target.to_s)&.include?(field.to_s) }

          expect(outcomes[:lost].to_a.map(&:id)).to be_empty
          expect(outcomes[:rejected].to_a.map(&:id)).to match_array(refused.map(&:id))
        end

        next unless SerialisationContract::COMPANIONS.key?(field)

        it "writes or rejects #{family} #{target}.#{field} alone in every profile" do
          lost = profiles(family).select { |profile| outcome(profile, target, { field => value }, *markers) == :lost }

          expect(lost.map(&:id)).to be_empty
        end
      end
    end

    # Alone, a field cannot show that it is written out of the XSD order.
    SerialisationContract::ALTERNATIVES[family].each do |alternative|
      it "writes all the #{family} transaction fields of a profile together, without #{alternative}" do
        outcomes = profiles(family).to_h do |profile|
          refused = SerialisationContract::REFUSED.dig(profile.id, 'transaction').to_a.map(&:to_sym)
          fields = targets[:transaction].except(:creditor_account, alternative, *refused)
          [profile.id, outcome(profile, :transaction, fields.transform_values(&:first), *fields.values.flat_map { |_value, *markers| markers })]
        end

        expect(outcomes.reject { |_id, outcome| outcome == :written }).to be_empty
      end
    end
  end

  SerialisationContract::ACCOUNT.each do |field, (value, marker)|
    it "writes or rejects direct_debit account.#{field} when every transaction has its own creditor_account" do
      lost = profiles(:direct_debit).select do |profile|
        outcome(profile, :account, { field => value }, marker, transaction: SerialisationContract::OTHER_CREDITOR) == :lost
      end

      expect(lost.map(&:id)).to be_empty
    end
  end

  it 'has a scenario for every optional field' do
    always_set = %i[name iban bic amount reference remittance_information
                    creditor_identifier mandate_id
                    message_identification creation_date_time]
    contact_details = SEPA::XmlBuilder::CONTACT_DETAILS_FIELDS.map(&:last) + %i[other_contacts preferred_method]
    credit_transfer, direct_debit = SerialisationContract::SCENARIOS.values_at(:credit_transfer, :direct_debit)
    {
      SEPA::CreditTransfer => credit_transfer[:message].keys, SEPA::DirectDebit => direct_debit[:message].keys,
      SEPA::DebtorAccount => credit_transfer[:account].keys, SEPA::CreditorAccount => direct_debit[:account].keys,
      SEPA::CreditTransferTransaction => credit_transfer[:transaction].keys,
      SEPA::DirectDebitTransaction => direct_debit[:transaction].keys,
      SEPA::Address => SEPA::XmlBuilder::POSTAL_ADDRESS_FIELDS.map(&:last), SEPA::ContactDetails => contact_details
    }.each do |model, covered|
      # A class-level writer is an ActiveModel setting such as `param_delimiter`, not a field.
      writers = model.public_instance_methods.grep(/\A[a-z_0-9]+=\z/).reject { |name| model.respond_to?(name) }
      writers.select! { |name| model.instance_method(name).owner.name.to_s.start_with?('SEPA::') }

      expect(writers.map { |name| name.to_s.delete_suffix('=').to_sym } - always_set - covered).to be_empty, model.name
    end
  end
end
