# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SEPA::CreditTransferTransaction do
  describe :initialize do
    it 'initializes a valid transaction' do
      expect(
        SEPA::CreditTransferTransaction.new(name: 'Telekomiker AG',
                                            iban: SEPA::TestData::CT_TX_IBAN,
                                            bic: SEPA::TestData::CT_TX_BIC,
                                            amount: 102.50,
                                            reference: 'XYZ-1234/123',
                                            remittance_information: 'Rechnung 123 vom 22.08.2013')
      ).to be_valid
    end
  end

  context 'Requested date' do
    around { |example| travel_to(Time.new(2025, 6, 15, 12, 0, 0)) { example.run } }

    it 'allows valid value' do
      expect(SEPA::CreditTransferTransaction).to accept(nil, Date.current, Date.current.next, '2025-06-15', Time.now, for: :requested_date)
    end

    it 'does not allow invalid value' do
      expect(SEPA::CreditTransferTransaction).not_to accept(Date.new(1999, 1, 1), Date.current.prev_day, '2025-06-14', 'tomorrow', 20_250_616,
                                                            for: :requested_date)
    end

    it 'defaults to today' do
      expect(SEPA::CreditTransferTransaction.new.requested_date).to eq(Date.new(2025, 6, 15))
    end

    it 'reports a value that is not a date' do
      expect(SEPA::CreditTransferTransaction.new(requested_date: 'tomorrow').errors_on(:requested_date)).to eq(['is not a date'])
    end
  end

  context 'Service level' do
    def service_level(attributes) = SEPA::CreditTransferTransaction.new(attributes).service_level

    it 'defaults to SEPA for EUR only' do
      expect(service_level({})).to eq('SEPA')
      expect(service_level(currency: 'CHF')).to be_nil
    end

    it 'keeps an explicit value' do
      expect(service_level(service_level: 'URGP')).to eq('URGP')
      expect(service_level(service_level: nil)).to be_nil
      expect(service_level('service_level' => nil)).to be_nil
    end
  end

  context 'Service level code' do
    it 'allows any code, the profile restricting it' do
      expect(SEPA::CreditTransferTransaction).to accept(nil, 'X', 'SDVA', 'NURG', for: :service_level)
    end

    it 'does not allow invalid value' do
      expect(SEPA::CreditTransferTransaction).not_to accept('', 'SEPAX', for: :service_level)
    end
  end

  context 'Local instrument and clearing id' do
    it 'allows valid value' do
      expect(SEPA::CreditTransferTransaction).to accept(nil, 'INST', 'X' * 35, for: %i[local_instrument clearing_id])
    end

    it 'does not allow invalid value' do
      expect(SEPA::CreditTransferTransaction).not_to accept('X' * 36, for: %i[local_instrument clearing_id])
    end
  end

  context 'Credit transfer mandate date of signature' do
    it 'allows valid value' do
      expect(SEPA::CreditTransferTransaction).to accept(nil, Date.new(2020, 2, 29), '2020-02-29', for: :credit_transfer_mandate_date_of_signature)
    end

    it 'does not allow invalid value' do
      expect(SEPA::CreditTransferTransaction).not_to accept('2021-02-29', 'invalid', for: :credit_transfer_mandate_date_of_signature)
    end
  end

  context 'Instructions for creditor agent' do
    it 'allows valid value' do
      expect(SEPA::CreditTransferTransaction).to accept(nil, '', [], [{ code: 'HOLD' }], [{ 'instruction_info' => 'X' * 140 }],
                                                        for: :instructions_for_creditor_agent)
    end

    it 'does not allow invalid value' do
      expect(SEPA::CreditTransferTransaction).not_to accept('HOLD', ['HOLD'], [{ info: 'Hold' }], [{ instruction_info: 'X' * 141 }],
                                                            for: :instructions_for_creditor_agent)
    end
  end

  context 'Instruction Priority' do
    it 'allows valid value' do
      expect(SEPA::CreditTransferTransaction).to accept(nil, 'HIGH', 'NORM', for: :instruction_priority)
    end

    it 'does not allow invalid value' do
      expect(SEPA::CreditTransferTransaction).not_to accept('LOW', 'high', for: :instruction_priority)
    end
  end

  context 'Charge Bearer' do
    it 'allows valid value' do
      expect(SEPA::CreditTransferTransaction).to accept(nil, 'DEBT', 'CRED', 'SHAR', 'SLEV', for: :charge_bearer)
    end

    it 'does not allow invalid value' do
      expect(SEPA::CreditTransferTransaction).not_to accept('INVALID', 'slev', for: :charge_bearer)
    end
  end

  context 'Creditor Address' do
    it 'accepts valid address_line' do
      expect(SEPA::CreditTransferTransaction).to accept(SEPA::Address.new(
                                                          country_code: 'CH', address_line1: 'Musterstrasse 123', address_line2: '1234 Musterstadt'
                                                        ), for: :creditor_address)
    end

    it 'accepts valid structured address' do
      expect(SEPA::CreditTransferTransaction).to accept(SEPA::Address.new(
                                                          country_code: 'CH', street_name: 'Mustergasse', building_number: '123',
                                                          post_code: '1234', town_name: 'Musterstadt'
                                                        ), for: :creditor_address)
    end
  end

  context 'Category Purpose' do
    it 'allows valid value' do
      expect(SEPA::CreditTransferTransaction).to accept(nil, 'SALA', 'INST', 'X' * 4, for: :category_purpose)
    end

    it 'does not allow invalid value' do
      expect(SEPA::CreditTransferTransaction).not_to accept('X' * 5, for: :category_purpose)
    end
  end

  context 'Purpose Code' do
    it 'allows valid value' do
      expect(SEPA::CreditTransferTransaction).to accept(nil, 'SALA', 'PENS', 'X' * 4, for: :purpose_code)
    end

    it 'does not allow invalid value' do
      expect(SEPA::CreditTransferTransaction).not_to accept('X' * 5, for: :purpose_code)
    end
  end

  context 'Ultimate Creditor Name' do
    it 'allows valid value' do
      expect(SEPA::CreditTransferTransaction).to accept(nil, 'Ultimate Corp', 'X' * 70, for: :ultimate_creditor_name)
    end

    it 'does not allow invalid value' do
      expect(SEPA::CreditTransferTransaction).not_to accept('X' * 71, for: :ultimate_creditor_name)
    end
  end

  context 'Ultimate Debtor Name' do
    it 'allows valid value' do
      expect(SEPA::CreditTransferTransaction).to accept(nil, 'Ultimate Debtor', 'X' * 70, for: :ultimate_debtor_name)
    end

    it 'does not allow invalid value' do
      expect(SEPA::CreditTransferTransaction).not_to accept('X' * 71, for: :ultimate_debtor_name)
    end
  end

  context 'Agent LEI' do
    it 'allows valid LEI' do
      expect(SEPA::CreditTransferTransaction).to accept(nil, SEPA::TestData::LEI, for: :agent_lei)
    end

    it 'does not allow invalid LEI' do
      expect(SEPA::CreditTransferTransaction).not_to accept('invalid', 'short', '529900t8bm49aursdo55', for: :agent_lei)
    end
  end

  context 'Creditor Contact Details' do
    it 'accepts valid contact details' do
      txn = SEPA::CreditTransferTransaction.new(
        name: 'Test AG', iban: SEPA::TestData::CT_TX_IBAN, amount: 100,
        creditor_contact_details: SEPA::ContactDetails.new(name: 'John Doe')
      )
      expect(txn.errors_on(:creditor_contact_details)).to be_empty
    end

    it 'propagates contact details validation errors' do
      txn = SEPA::CreditTransferTransaction.new(
        name: 'Test AG', iban: SEPA::TestData::CT_TX_IBAN, amount: 100,
        creditor_contact_details: SEPA::ContactDetails.new(name_prefix: 'INVALID')
      )
      expect(txn.errors_on(:creditor_contact_details)).not_to be_empty
    end

    it 'accepts nil contact details' do
      txn = SEPA::CreditTransferTransaction.new(
        name: 'Test AG', iban: SEPA::TestData::CT_TX_IBAN, amount: 100
      )
      expect(txn.errors_on(:creditor_contact_details)).to be_empty
    end
  end

  describe 'Regulatory Reportings extended validation' do
    it 'validates authority name max 140 characters' do
      txn = SEPA::CreditTransferTransaction.new(
        name: 'Test AG', iban: SEPA::TestData::CT_TX_IBAN, amount: 100,
        regulatory_reportings: [{ authority: { name: 'X' * 141 } }]
      )
      expect(txn.errors_on(:regulatory_reportings).join).to include('authority name exceeds 140')
    end

    it 'validates authority country code format' do
      txn = SEPA::CreditTransferTransaction.new(
        name: 'Test AG', iban: SEPA::TestData::CT_TX_IBAN, amount: 100,
        regulatory_reportings: [{ authority: { country: 'DEU' } }]
      )
      expect(txn.errors_on(:regulatory_reportings).join).to include('authority country must be a 2-letter code')
    end

    it 'names the unknown keys, which would be lost' do
      {
        { indicateur: 'CRED' } => 'entry 0 has unknown keys: indicateur',
        { authority: { nom: 'Bundesbank' } } => 'entry 0 authority has unknown keys: nom',
        { details: [{ info: 'Info line' }] } => 'entry 0 detail 0 has unknown keys: info',
        { details: [{ amount: { cents: 100 } }] } => 'entry 0 detail 0 amount has unknown keys: cents'
      }.each do |reporting, message|
        expect(SEPA::CreditTransferTransaction.new(regulatory_reportings: [reporting]).errors_on(:regulatory_reportings)).to eq([message])
      end
    end

    it 'reports a value of the wrong type' do
      {
        'CRED' => 'must be an Array',
        ['CRED'] => 'entry 0 must be a Hash',
        [{ details: 'Info line' }] => 'entry 0 details must be an Array',
        [{ details: ['Info line'] }] => 'entry 0 detail 0 must be a Hash',
        [{ authority: 'Bundesbank' }] => 'entry 0 authority must be a Hash',
        ([{ indicator: 'CRED' }] * 11) => 'maximum 10 entries',
        [{ details: [{ amount: { value: Float::NAN, currency: 'EUR' } }] }] => 'entry 0 detail 0 amount value must be finite'
      }.each do |reportings, message|
        expect(SEPA::CreditTransferTransaction.new(regulatory_reportings: reportings).errors_on(:regulatory_reportings)).to eq([message])
      end
    end

    it 'converts a detail date' do
      ['2025-01-05', Time.new(2025, 1, 5, 12), DateTime.new(2025, 1, 5)].each do |date|
        txn = SEPA::CreditTransferTransaction.new(regulatory_reportings: [{ details: [{ date: date }] }])
        expect(txn.errors_on(:regulatory_reportings)).to be_empty
        expect(txn.regulatory_reportings).to eq([{ details: [{ date: Date.new(2025, 1, 5) }] }])
      end
    end

    it 'validates detail date is a Date' do
      txn = SEPA::CreditTransferTransaction.new(
        name: 'Test AG', iban: SEPA::TestData::CT_TX_IBAN, amount: 100,
        regulatory_reportings: [{ details: [{ date: '01/05/2025' }] }]
      )
      expect(txn.errors_on(:regulatory_reportings).join).to include('date must be a Date')
    end

    it 'validates detail country code format' do
      txn = SEPA::CreditTransferTransaction.new(
        name: 'Test AG', iban: SEPA::TestData::CT_TX_IBAN, amount: 100,
        regulatory_reportings: [{ details: [{ country: 'DEU' }] }]
      )
      expect(txn.errors_on(:regulatory_reportings).join).to include('country must be a 2-letter code')
    end

    it 'validates detail amount requires value and currency' do
      txn = SEPA::CreditTransferTransaction.new(
        name: 'Test AG', iban: SEPA::TestData::CT_TX_IBAN, amount: 100,
        regulatory_reportings: [{ details: [{ amount: { value: 100 } }] }]
      )
      expect(txn.errors_on(:regulatory_reportings).join).to include('amount must have :value and :currency')
    end

    it 'validates detail amount currency format' do
      txn = SEPA::CreditTransferTransaction.new(
        name: 'Test AG', iban: SEPA::TestData::CT_TX_IBAN, amount: 100,
        regulatory_reportings: [{ details: [{ amount: { value: 100, currency: 'EU' } }] }]
      )
      expect(txn.errors_on(:regulatory_reportings).join).to include('amount currency invalid')
    end

    it 'validates detail amount value is numeric' do
      txn = SEPA::CreditTransferTransaction.new(
        name: 'Test AG', iban: SEPA::TestData::CT_TX_IBAN, amount: 100,
        regulatory_reportings: [{ details: [{ amount: { value: 'abc', currency: 'EUR' } }] }]
      )
      expect(txn.errors_on(:regulatory_reportings).join).to include('amount value must be numeric')
    end

    it 'validates type and type_proprietary are mutually exclusive' do
      txn = SEPA::CreditTransferTransaction.new(
        name: 'Test AG', iban: SEPA::TestData::CT_TX_IBAN, amount: 100,
        regulatory_reportings: [{ details: [{ type: 'A', type_proprietary: 'B' }] }]
      )
      expect(txn.errors_on(:regulatory_reportings).join).to include('mutually exclusive')
    end

    it 'validates detail type max 35 characters' do
      txn = SEPA::CreditTransferTransaction.new(
        name: 'Test AG', iban: SEPA::TestData::CT_TX_IBAN, amount: 100,
        regulatory_reportings: [{ details: [{ type: 'X' * 36 }] }]
      )
      expect(txn.errors_on(:regulatory_reportings).join).to include('type too long')
    end

    it 'accepts valid regulatory reporting with all detail fields' do
      txn = SEPA::CreditTransferTransaction.new(
        name: 'Test AG', iban: SEPA::TestData::CT_TX_IBAN, bic: SEPA::TestData::CT_TX_BIC, amount: 100,
        regulatory_reportings: [{
          indicator: 'CRED',
          authority: { name: 'Bundesbank', country: 'DE' },
          details: [{
            type: 'PAYMENT',
            date: Date.new(2025, 1, 1),
            country: 'DE',
            code: 'ABC',
            amount: { value: 100, currency: 'EUR' },
            information: ['Info line']
          }]
        }]
      )
      expect(txn.errors_on(:regulatory_reportings)).to be_empty
    end
  end
end
