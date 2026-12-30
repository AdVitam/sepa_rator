# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SEPA::CharsetApplicable do
  let(:address) { SEPA::Address.new(country_code: 'DE', town_name: 'München') }
  let(:contact) { SEPA::ContactDetails.new(name: 'José', other_contacts: [{ channel_type: 'SKPE', id: 'josé' }]) }
  let(:creditor_account) do
    SEPA::CreditorAccount.new(name: 'Gläubiger', iban: SEPA::TestData::DEBTOR_IBAN, creditor_identifier: SEPA::TestData::CREDITOR_IDENTIFIER,
                              address: SEPA::Address.new(country_code: 'DE', town_name: 'Köln'))
  end
  let(:attributes) do
    direct_debit_transaction(name: +'Müller', reference: +'REF-1', debtor_address: address, debtor_contact_details: contact, creditor_account: creditor_account)
  end
  let(:transaction) do
    message = direct_debit_message(profile: SEPA::Profiles::EPC::SDD_08)
    message.add_transaction(attributes)
    message.transactions.first
  end

  it 'freezes the added transaction with everything it holds' do
    expect { transaction.name = 'Other' }.to raise_error(FrozenError)
    expect { transaction.name << 'x' }.to raise_error(FrozenError)
    expect { transaction.debtor_address.town_name = 'Berlin' }.to raise_error(FrozenError)
    expect { transaction.debtor_contact_details.other_contacts.first[:id] = 'x' }.to raise_error(FrozenError)
    expect { transaction.creditor_account.name = 'Other' }.to raise_error(FrozenError)
    expect { transaction.creditor_account.address.town_name = 'Berlin' }.to raise_error(FrozenError)
  end

  it 'can still be validated once frozen' do
    [transaction, transaction.creditor_account].each do |model|
      expect([model.valid?, model.validate, model.errors.to_a]).to eq([true, true, []])
    end

    invalid = SEPA::Address.new(town_name: 'Berlin').freeze
    expect(invalid).not_to be_valid
    expect(invalid.errors[:country_code]).not_to be_empty
  end

  it 'leaves the objects of the caller unchanged and mutable' do
    expect(transaction.name).to eq('Muller')
    expect(transaction.debtor_address.town_name).to eq('Munchen')

    expect(attributes[:name]).to eq('Müller')
    expect(address.town_name).to eq('München')
    expect(contact.name).to eq('José')
    expect(creditor_account.address.town_name).to eq('Köln')
    expect([attributes[:name], attributes[:reference], address, contact, creditor_account, creditor_account.address]).to all(satisfy { |object| !object.frozen? })

    address.town_name = 'Berlin'
    expect(transaction.debtor_address.town_name).to eq('Munchen')
  end

  it 'does not freeze the texts of the caller' do
    code = +'DE'
    address.country_code = code
    contact.email_address = 'a@example.com'
    states = -> { [code, address.country_code, address.town_name, contact.name, contact.email_address].map(&:frozen?) }

    expect { transaction }.not_to(change { states.call })
    expect(code).not_to be_frozen
  end

  it 'lets the caller validate and reuse objects already added' do
    message = direct_debit_message(profile: SEPA::Profiles::EPC::SDD_08)
    objects = [address, contact, creditor_account]
    expect(objects).to all(be_valid)

    2.times { message.add_transaction(attributes) }

    expect(objects).to all(be_valid)
    expect(message.transactions.size).to eq(2)
  end

  it 'leaves an address set on the message account after construction unchanged' do
    message = direct_debit_message(profile: SEPA::Profiles::EPC::SDD_08)
    message.account.address = address
    message.add_transaction(direct_debit_transaction)

    expect(message.to_xml).to have_xml('//Cdtr/PstlAdr/TwnNm', 'Munchen')
    expect(address.town_name).to eq('München')
  end

  it 'keeps the address read from the message account, for a later change to reach the file' do
    message = direct_debit_message(profile: SEPA::Profiles::EPC::SDD_08, address: address)
    message.add_transaction(direct_debit_transaction)
    read = message.account.address
    expect(message).to be_valid

    read.town_name = 'Köln'
    expect(message.to_xml).to have_xml('//Cdtr/PstlAdr/TwnNm', 'Koln')
    expect(address.town_name).to eq('München')
  end

  it 'leaves e-mails, URLs and contact identifiers out of the conversion' do
    details = SEPA::ContactDetails.new(name: 'A_B', email_address: 'jane_doe@example.com', url_address: 'https://example.com/~jane?a=1&b=2',
                                       other_contacts: [{ channel_type: 'CHAT', id: 'jane_doe@chat' }])
    xml = build_ct(SEPA::Profiles::EPC::SCT_13, contact_details: details) { |sct| sct.add_transaction(credit_transfer_transaction) }.to_xml

    { Nm: 'A-B', EmailAdr: 'jane_doe@example.com', URLAdr: 'https://example.com/~jane?a=1&b=2', 'Othr/Id': 'jane_doe@chat' }.each do |tag, text|
      expect(xml).to have_xml("//Dbtr/CtctDtls/#{tag}", text)
    end
  end

  it 'rejects a text the character set empties' do
    sct = credit_transfer_message(profile: SEPA::Profiles::EPC::SCT_13)
    {
      reference: '«»', remittance_information: '“”', ultimate_debtor_name: '„“',
      instructions_for_creditor_agent: [{ code: 'HOLD', instruction_info: '«»' }],
      regulatory_reportings: [{ indicator: 'CRED', details: [{ information: ['«»'] }] }],
      creditor_address: SEPA::Address.new(country_code: 'FR', town_name: '«»')
    }.each do |field, value|
      expect { sct.add_transaction(credit_transfer_transaction(field => value)) }
        .to raise_error(SEPA::ValidationError, /has no character the profile accepts/), field.to_s
    end

    sct.add_transaction(credit_transfer_transaction)
    sct.initiation_source_name = '«»'
    expect { sct.to_xml }.to raise_error(SEPA::ValidationError, /Initiation source name is too short/)
  end

  it 'replaces invalid bytes with dots, and rejects a text made of them' do
    [SEPA::Profiles::EPC::SCT_09, SEPA::Profiles::ISO::SCT_09].product(%i[name remittance_information]).each do |profile, field|
      sct = build_ct(profile) { |message| message.add_transaction(credit_transfer_transaction(field => "Andr\xE9")) }

      expect(sct.to_xml).to include('>Andr.</')
      expect { sct.add_transaction(credit_transfer_transaction(field => "\xE9\xE8 \xFF")) }
        .to raise_error(SEPA::ValidationError, /has no character the profile accepts/), "#{profile.id} #{field}"
    end
  end

  it 'counts a blank text as nil' do
    sct = credit_transfer_message(profile: SEPA::Profiles::EPC::SCT_13)
    sct.initiation_source_name = ' '
    sct.add_transaction(credit_transfer_transaction(ultimate_debtor_name: ' ', remittance_information: ''))

    expect(sct.to_xml).not_to match(/InitnSrc|UltmtDbtr|RmtInf/)
  end

  it 'refuses a blank value that would change the payment' do
    transfer = %i[reference requested_date currency service_level local_instrument charge_bearer category_purpose clearing_id]
    collection = %i[sequence_type local_instrument requested_date currency original_mandate_id original_debtor_account]

    transfer.each do |field|
      expect { credit_transfer_message.add_transaction(credit_transfer_transaction(field => ' ')) }.to raise_error(SEPA::ValidationError), field.to_s
    end
    collection.each do |field|
      expect { direct_debit_message.add_transaction(direct_debit_transaction(field => ' ')) }.to raise_error(SEPA::ValidationError), field.to_s
    end
  end

  it 'refuses a blank code or date in a nested value' do
    reportings = [{ indicator: '' }, { authority: { country: '' } }, { details: [{ code: '' }] }, { details: [{ date: ' ' }] }, { details: [{ amount: { currency: '' } }] }]

    reportings.each do |reporting|
      expect(SEPA::CreditTransferTransaction.new(regulatory_reportings: [reporting]).errors_on(:regulatory_reportings)).not_to be_empty, reporting.to_s
    end
    expect(SEPA::CreditTransferTransaction.new(instructions_for_creditor_agent: [{ code: '' }]).errors_on(:instructions_for_creditor_agent)).not_to be_empty
    expect(SEPA::ContactDetails.new(other_contacts: [{ channel_type: '' }]).errors_on(:other_contacts)).not_to be_empty
  end

  it 'refuses a collection given as a single nested value' do
    [%w[a b], { a: 1 }, Set['a'], Object.new].each do |value|
      entries = {
        instructions_for_creditor_agent: [{ code: value }, { instruction_info: value }],
        regulatory_reportings: [{ indicator: value }, { authority: { name: value } }, { authority: { country: value } },
                                { details: [{ type_proprietary: value }] }, { details: [{ date: value }] }, { details: [{ amount: { value: value } }] }]
      }.flat_map { |attribute, list| list.map { |entry| [attribute, entry] } }

      entries.each do |attribute, entry|
        expect { SEPA::CreditTransferTransaction.new(attribute => [entry]) }.to raise_error(SEPA::ValidationError, /must be a text, a number or a date, got #{value.class}/), entry.to_s
      end
      expect { SEPA::ContactDetails.new(other_contacts: [{ id: value }]) }.to raise_error(SEPA::ValidationError, /\Aid must be a text, a number or a date/)
    end
  end

  it 'refuses a Set or an object given as a list or inside one' do
    [Set['a'], [Set['a']], [Object.new]].each do |value|
      expect { SEPA::CreditTransferTransaction.new(additional_remittance_information: value) }
        .to raise_error(SEPA::ValidationError, /\Aan entry must be a text, a number or a date/), value.to_s
    end
  end

  it 'refuses a collection inside a list of texts' do
    [[%w[a b]], { a: 'x' }].each do |value|
      transaction = SEPA::CreditTransferTransaction.new(regulatory_reportings: [{ details: [{ information: value }] }])
      expect(transaction.errors_on(:regulatory_reportings)).to include(/information 0 must be a String/)
    end
  end

  it 'rejects a Hash given in place of an object' do
    message = direct_debit_message(profile: SEPA::Profiles::EPC::SDD_08)

    %i[debtor_address debtor_contact_details creditor_account original_creditor_account].each do |field|
      expect { message.add_transaction(direct_debit_transaction(field => { name: 'x' })) }.to raise_error(SEPA::ValidationError, /must be a/)
    end
    %i[address contact_details].each { |field| expect(direct_debit_message(field => { name: 'x' })).not_to be_valid, field.to_s }
  end

  it 'applies the character set to the texts of nested values, not to their codes' do
    transaction = SEPA::CreditTransferTransaction.new(
      additional_remittance_information: ['Café'],
      instructions_for_creditor_agent: [{ code: 'CHQB', instruction_info: 'Chèque' }],
      regulatory_reportings: [{ indicator: 'CRED', authority: { name: 'Autorité', country: 'FR' },
                                details: [{ type_proprietary: 'Déclaré', code: 'É', information: %w[Détail] }, { type: 'Impôt' }] }]
    ).apply_charset(SEPA::Charset::EPC)

    expect(transaction.additional_remittance_information).to eq(['Cafe'])
    expect(transaction.instructions_for_creditor_agent).to eq([{ code: 'CHQB', instruction_info: 'Cheque' }])
    expect(transaction.regulatory_reportings).to eq(
      [{ indicator: 'CRED', authority: { name: 'Autorite', country: 'FR' },
         details: [{ type_proprietary: 'Declare', code: 'É', information: %w[Detail] }, { type: 'Impot' }] }]
    )
  end
end
