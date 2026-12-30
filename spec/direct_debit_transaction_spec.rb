# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SEPA::DirectDebitTransaction do
  describe :initialize do
    it 'creates a valid transaction' do
      expect(
        SEPA::DirectDebitTransaction.new(name: 'Zahlemann & Söhne Gbr',
                                         bic: SEPA::TestData::DD_TX_ALT_BIC,
                                         iban: 'DE21500500009876543210',
                                         amount: 39.99,
                                         reference: 'XYZ-1234/123',
                                         remittance_information: 'Vielen Dank für Ihren Einkauf!',
                                         mandate_id: 'K-02-2011-12345',
                                         mandate_date_of_signature: Date.new(2011, 1, 25))
      ).to be_valid
    end
  end

  context 'Debtor Address' do
    it 'accepts valid address_line' do
      expect(SEPA::DirectDebitTransaction).to accept(SEPA::Address.new(
                                                       country_code: 'CH', address_line1: 'Musterstrasse 123', address_line2: '1234 Musterstadt'
                                                     ), for: :debtor_address)
    end

    it 'accepts valid structured address' do
      expect(SEPA::DirectDebitTransaction).to accept(SEPA::Address.new(
                                                       country_code: 'CH', street_name: 'Mustergasse', building_number: '123',
                                                       post_code: '1234', town_name: 'Musterstadt'
                                                     ), for: :debtor_address)
    end
  end

  context 'Creditor Account' do
    it 'propagates errors from invalid creditor_account' do
      invalid_account = SEPA::CreditorAccount.new(name: '', iban: 'INVALID')
      transaction = SEPA::DirectDebitTransaction.new(
        direct_debit_transaction(creditor_account: invalid_account)
      )

      expect(transaction).not_to be_valid
      expect(transaction.errors[:creditor_account]).not_to be_empty
    end

    it 'refuses initiating party identifiers, which belong to the message account' do
      { initiating_party_bic: SEPA::TestData::DEBTOR_BIC, initiating_party_lei: SEPA::TestData::LEI }.each do |field, value|
        account = SEPA::CreditorAccount.new(name: 'Creditor', iban: SEPA::TestData::DEBTOR_IBAN,
                                            creditor_identifier: SEPA::TestData::CREDITOR_IDENTIFIER, field => value)
        transaction = SEPA::DirectDebitTransaction.new(creditor_account: account)

        expect(transaction.errors_on(:creditor_account)).to eq(['initiating_party_* is ignored: set it on the message account instead'])
      end
    end
  end

  context 'Original Creditor Account' do
    def original(attributes) = SEPA::CreditorAccount.new(attributes)

    it 'accepts a name, a creditor identifier or both' do
      identifier = SEPA::TestData::CREDITOR_IDENTIFIER
      expect(SEPA::DirectDebitTransaction).to accept(nil, original(name: 'Former'), original(creditor_identifier: identifier),
                                                     original(name: 'Former', creditor_identifier: identifier), for: :original_creditor_account)
    end

    it 'does not accept an empty account or an invalid creditor identifier' do
      expect(SEPA::DirectDebitTransaction).not_to accept(original({}), original(name: '', creditor_identifier: ' '),
                                                         original(name: 'Former', creditor_identifier: 'invalid'), original(name: 'x' * 71), for: :original_creditor_account)
    end
  end

  context 'Original Creditor Account with fields the amendment cannot hold' do
    it 'names them' do
      account = SEPA::CreditorAccount.new(name: 'Former', iban: SEPA::TestData::DEBTOR_IBAN, initiating_party_bic: SEPA::TestData::DEBTOR_BIC)

      expect(SEPA::DirectDebitTransaction.new(original_creditor_account: account).errors_on(:original_creditor_account))
        .to eq(['cannot hold iban, initiating_party_bic'])
    end

    { iban: SEPA::TestData::DEBTOR_IBAN, bic: SEPA::TestData::DEBTOR_BIC, agent_lei: SEPA::TestData::LEI, clearing_id: '99001',
      initiating_party_bic: SEPA::TestData::DEBTOR_BIC, initiating_party_lei: SEPA::TestData::LEI }.each do |field, value|
      it "refuses #{field}" do
        account = SEPA::CreditorAccount.new(name: 'Former', field => value)

        expect(SEPA::DirectDebitTransaction.new(original_creditor_account: account).errors_on(:original_creditor_account)).to eq(["cannot hold #{field}"])
      end
    end
  end

  context 'Original Creditor Account with an address or contact' do
    it 'validates them' do
      account = SEPA::CreditorAccount.new(name: 'Former', address: SEPA::Address.new(town_name: 'Berlin'),
                                          contact_details: SEPA::ContactDetails.new(other_contacts: [{ channel_type: 'CHAT', foo: 1 }]))

      expect(SEPA::DirectDebitTransaction.new(original_creditor_account: account).errors_on(:original_creditor_account))
        .to contain_exactly(/Country code can't be blank/, /unknown keys: foo/)
    end
  end

  context 'Original Debtor Account' do
    it 'accepts valid IBAN' do
      expect(SEPA::DirectDebitTransaction).to accept(nil, 'DE21500500009876543210', for: :original_debtor_account)
    end

    it 'does not accept invalid value' do
      expect(SEPA::DirectDebitTransaction).not_to accept('INVALID', 'XX00000000',
                                                         'de21500500009876543210',
                                                         'DE21 5005 0000 9876 5432 10',
                                                         for: :original_debtor_account)
    end
  end

  context 'Charge Bearer' do
    it 'allows valid value' do
      expect(SEPA::DirectDebitTransaction).to accept(nil, 'DEBT', 'CRED', 'SHAR', 'SLEV', for: :charge_bearer)
    end

    it 'does not allow invalid value' do
      expect(SEPA::DirectDebitTransaction).not_to accept('INVALID', 'slev', for: :charge_bearer)
    end
  end

  context 'Original Mandate ID' do
    it 'allows valid value' do
      expect(SEPA::DirectDebitTransaction).to accept(nil, 'OLD-MANDATE-123', 'X' * 35, for: :original_mandate_id)
    end

    it 'does not allow invalid value' do
      expect(SEPA::DirectDebitTransaction).not_to accept('X' * 36, '!@#$%', for: :original_mandate_id)
    end
  end

  context 'Instruction Priority' do
    it 'allows valid value' do
      expect(SEPA::DirectDebitTransaction).to accept(nil, 'HIGH', 'NORM', for: :instruction_priority)
    end

    it 'does not allow invalid value' do
      expect(SEPA::DirectDebitTransaction).not_to accept('LOW', 'high', for: :instruction_priority)
    end
  end

  context 'Electronic Signature' do
    it 'accepts up to 1025 characters' do
      expect(SEPA::DirectDebitTransaction).to accept(nil, 'MAR-2026/0001', 'x' * 1025, for: :electronic_signature)
    end

    it 'refuses a blank, unwritable or longer value rather than dropping it' do
      expect(SEPA::DirectDebitTransaction).not_to accept('', '  ', "AB\nCD", "AB\u0000CD", "AB\xFF", 'x' * 1026, for: :electronic_signature)
    end

    it 'keeps characters outside the EPC repertoire' do
      signature = 'q1_Zé@&€=='

      expect(SEPA::DirectDebitTransaction.new(electronic_signature: signature).electronic_signature).to eq(signature)
    end
  end

  context 'Mandate Date of Signature' do
    around { |example| travel_to(Time.new(2025, 6, 15, 12, 0, 0)) { example.run } }

    it 'accepts valid value' do
      expect(SEPA::DirectDebitTransaction).to accept(Date.today, Date.today - 1, '2010-12-01', Time.now, for: :mandate_date_of_signature)
    end

    it 'does not accept invalid value' do
      expect(SEPA::DirectDebitTransaction).not_to accept(nil, '', '2010-13-01', 'invalid', Date.today + 1,
                                                         for: :mandate_date_of_signature)
    end
  end

  context 'Purpose Code' do
    it 'allows valid value' do
      expect(SEPA::DirectDebitTransaction).to accept(nil, 'SALA', 'PENS', 'X' * 4, for: :purpose_code)
    end

    it 'does not allow invalid value' do
      expect(SEPA::DirectDebitTransaction).not_to accept('X' * 5, for: :purpose_code)
    end
  end

  context 'Ultimate Debtor Name' do
    it 'allows valid value' do
      expect(SEPA::DirectDebitTransaction).to accept(nil, 'Ultimate Debtor', 'X' * 70, for: :ultimate_debtor_name)
    end

    it 'does not allow invalid value' do
      expect(SEPA::DirectDebitTransaction).not_to accept('X' * 71, for: :ultimate_debtor_name)
    end
  end

  context 'Ultimate Creditor Name' do
    it 'allows valid value' do
      expect(SEPA::DirectDebitTransaction).to accept(nil, 'Ultimate Creditor', 'X' * 70, for: :ultimate_creditor_name)
    end

    it 'does not allow invalid value' do
      expect(SEPA::DirectDebitTransaction).not_to accept('X' * 71, for: :ultimate_creditor_name)
    end
  end

  context 'Requested date' do
    around { |example| travel_to(Time.new(2025, 6, 15, 12, 0, 0)) { example.run } }

    it 'allows valid value' do
      expect(SEPA::DirectDebitTransaction).to accept(nil, Date.today.next, '2025-06-16', for: :requested_date)
    end

    it 'does not allow invalid value' do
      expect(SEPA::DirectDebitTransaction).not_to accept(Date.new(1999, 1, 1), Date.today, 'tomorrow', for: :requested_date)
    end

    it 'defaults to tomorrow' do
      expect(SEPA::DirectDebitTransaction.new.requested_date).to eq(Date.new(2025, 6, 16))
    end
  end

  context 'SMNDA amendment' do
    it 'rejects same_mandate_new_debtor_agent combined with original_debtor_account' do
      tx = SEPA::DirectDebitTransaction.new(direct_debit_transaction.merge(
                                              same_mandate_new_debtor_agent: true,
                                              original_debtor_account: 'NL08RABO0135742099'
                                            ))
      expect(tx).not_to be_valid
      expect(tx.errors[:same_mandate_new_debtor_agent]).to include('cannot be combined with original_debtor_account')
    end

    it 'accepts only a boolean' do
      expect(SEPA::DirectDebitTransaction).to accept(nil, true, false, for: :same_mandate_new_debtor_agent)
      expect(SEPA::DirectDebitTransaction).not_to accept('', 'false', for: :same_mandate_new_debtor_agent)
    end

    it 'accepts either one alone' do
      expect(SEPA::DirectDebitTransaction.new(direct_debit_transaction.merge(same_mandate_new_debtor_agent: true))).to be_valid
      expect(SEPA::DirectDebitTransaction.new(direct_debit_transaction.merge(original_debtor_account: 'NL08RABO0135742099'))).to be_valid
    end
  end

  context 'Agent LEI' do
    it 'allows valid LEI' do
      expect(SEPA::DirectDebitTransaction).to accept(nil, SEPA::TestData::LEI, for: :agent_lei)
    end

    it 'does not allow invalid LEI' do
      expect(SEPA::DirectDebitTransaction).not_to accept('invalid', 'short', for: :agent_lei)
    end
  end

  context 'Debtor Contact Details' do
    it 'accepts valid contact details' do
      txn = SEPA::DirectDebitTransaction.new(
        name: 'Test GmbH', iban: 'DE21500500009876543210', bic: SEPA::TestData::DD_TX_ALT_BIC,
        amount: 39.99, mandate_id: 'K-02-2011-12345', mandate_date_of_signature: Date.new(2011, 1, 25),
        debtor_contact_details: SEPA::ContactDetails.new(name: 'John Doe')
      )
      expect(txn.errors_on(:debtor_contact_details)).to be_empty
    end

    it 'propagates contact details validation errors' do
      txn = SEPA::DirectDebitTransaction.new(
        name: 'Test GmbH', iban: 'DE21500500009876543210', bic: SEPA::TestData::DD_TX_ALT_BIC,
        amount: 39.99, mandate_id: 'K-02-2011-12345', mandate_date_of_signature: Date.new(2011, 1, 25),
        debtor_contact_details: SEPA::ContactDetails.new(other_contacts: 'INVALID')
      )
      expect(txn.errors_on(:debtor_contact_details)).not_to be_empty
    end
  end
end
