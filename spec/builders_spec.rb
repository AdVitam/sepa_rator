# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SEPA::Builders do
  def ct_xml(profile, transaction = {}, account = {})
    build_ct(profile, account) { |sct| sct.add_transaction(credit_transfer_transaction(transaction)) }.to_xml
  end

  def dd_xml(profile, transaction = {}, account = {})
    build_dd(profile, account) { |sdd| sdd.add_transaction(direct_debit_transaction(transaction)) }.to_xml
  end

  def children(xml, xpath)
    Nokogiri::XML(xml).remove_namespaces!.at_xpath(xpath).element_children.map(&:name)
  end

  describe 'payment type information' do
    it 'writes the local instrument between the service level and the category purpose' do
      xml = ct_xml(SEPA::Profiles::ISO::SCT_09, local_instrument: 'INST', category_purpose: 'SALA', instruction_priority: 'HIGH')

      expect(children(xml, '//PmtInf/PmtTpInf')).to eq %w[InstrPrty SvcLvl LclInstrm CtgyPurp]
    end

    it 'writes a local instrument on its own' do
      xml = ct_xml(SEPA::Profiles::ISO::SCT_09, local_instrument: 'INST', service_level: nil)

      expect(children(xml, '//PmtInf/PmtTpInf')).to eq %w[LclInstrm]
    end

    it 'writes the Swiss ITP instrument as a code' do
      expect(ct_xml(SEPA::Profiles::SPS::SCT_09, local_instrument: 'ITP')).to have_xml('//PmtTpInf/LclInstrm/Cd', 'ITP')
    end
  end

  describe 'charge bearer' do
    it 'defaults to SLEV with a service level only' do
      expect(ct_xml(SEPA::Profiles::ISO::SCT_09)).to have_xml('//PmtInf/ChrgBr', 'SLEV')
      expect(ct_xml(SEPA::Profiles::ISO::SCT_09, service_level: nil)).not_to have_xml('//ChrgBr')
    end
  end

  describe 'structured remittance information' do
    def reference_xml(profile, attributes)
      ct_xml(profile, remittance_information: nil, structured_remittance_information: '210000000003139471430009017', **attributes)
    end

    %w[RADM RPIN FXDR DISP PUOR SCOR].each do |type|
      it "writes the #{type} reference type as a code" do
        expect(reference_xml(SEPA::Profiles::ISO::SCT_09, structured_remittance_reference_type: type)).to have_xml('//CdtrRefInf/Tp/CdOrPrtry/Cd', type)
      end
    end

    it 'writes any other reference type as proprietary' do
      xml = reference_xml(SEPA::Profiles::SPS::SCT_09, structured_remittance_reference_type: 'QRR', iban: 'CH4431999123000889012',
                                                       service_level: nil, currency: 'CHF')

      expect(xml).to have_xml('//CdtrRefInf/Tp/CdOrPrtry/Prtry', 'QRR')
      expect(xml).to have_xml('//CdtrRefInf/Ref', '210000000003139471430009017')
    end
  end

  describe 'agents' do
    let(:swiss_iban) { 'CH9300762011623852957' }

    it 'writes the clearing id after the BIC and before the LEI' do
      xml = ct_xml(SEPA::Profiles::ISO::SCT_09, clearing_id: '99001', agent_lei: SEPA::TestData::LEI)

      expect(children(xml, '//CdtrAgt/FinInstnId')).to eq %w[BICFI ClrSysMmbId LEI]
      expect(children(xml, '//CdtrAgt/FinInstnId/ClrSysMmbId')).to eq %w[MmbId]
    end

    it 'writes a creditor agent known by its clearing id only' do
      xml = ct_xml(SEPA::Profiles::SPS::SCT_09, bic: nil, iban: swiss_iban, clearing_id: '00762', currency: 'CHF', service_level: nil)

      expect(children(xml, '//CdtrAgt/FinInstnId')).to eq %w[ClrSysMmbId]
      expect(xml).to have_xml('//CdtrAgt/FinInstnId/ClrSysMmbId/ClrSysId/Cd', 'CHBCC')
      expect(xml).to have_xml('//CdtrAgt/FinInstnId/ClrSysMmbId/MmbId', '00762')
    end

    it 'writes the clearing id of a direct debit creditor' do
      expect(dd_xml(SEPA::Profiles::ISO::SDD_08, {}, clearing_id: '99001')).to have_xml('//CdtrAgt/FinInstnId/ClrSysMmbId/MmbId', '99001')
    end

    [SEPA::Profiles::SPS::SCT_03, SEPA::Profiles::SPS::SCT_09, SEPA::Profiles::SPS::SCT_13].each do |profile|
      it "derives the debtor clearing id from a Swiss IBAN in #{profile.id}" do
        xml = ct_xml(profile, {}, bic: nil, iban: swiss_iban)

        expect(children(xml, '//DbtrAgt/FinInstnId')).to eq %w[ClrSysMmbId]
        expect(xml).to have_xml('//DbtrAgt/FinInstnId/ClrSysMmbId/MmbId', '00762')
      end
    end

    it 'prefers the BIC, then the explicit clearing id, to the one of the IBAN' do
      expect(children(ct_xml(SEPA::Profiles::SPS::SCT_09, {}, iban: swiss_iban), '//DbtrAgt/FinInstnId')).to eq %w[BICFI]
      expect(ct_xml(SEPA::Profiles::SPS::SCT_09, {}, bic: nil, clearing_id: '00230', iban: swiss_iban)).to have_xml('//DbtrAgt//MmbId', '00230')
    end

    it 'does not derive the clearing id of a foreign IBAN or a profile without a clearing system' do
      [[SEPA::Profiles::SPS::SCT_13, SEPA::TestData::DEBTOR_IBAN], [SEPA::Profiles::ISO::SCT_13, swiss_iban]].each do |profile, iban|
        expect(ct_xml(profile, {}, bic: nil, iban: iban)).to have_xml('//DbtrAgt/FinInstnId/Othr/Id', 'NOTPROVIDED')
      end
    end
  end

  describe 'amounts' do
    it 'writes an amount beyond the precision of a Float' do
      xml = ct_xml(SEPA::Profiles::ISO::SCT_09, amount: '999999999999999.99')

      expect(xml).to have_xml('//InstdAmt', '999999999999999.99')
      expect(xml).to have_xml('//CtrlSum', '999999999999999.99')
    end

    { 100 => '100.00', 12.5 => '12.50', 0.1 + 0.2 => '0.30', BigDecimal('1.23456') => '1.23456', BigDecimal('9999999999999.99') => '9999999999999.99' }.each do |value, text|
      it "writes the #{value.class} reporting amount #{text}" do
        xml = ct_xml(SEPA::Profiles::ISO::SCT_09, regulatory_reportings: [{ details: [{ amount: { value: value, currency: 'EUR' } }] }])

        expect(xml).to have_xml('//RgltryRptg/Dtls/Amt', text)
      end
    end

    it 'rejects a reporting amount with more decimals than the schema allows' do
      reporting = { details: [{ amount: { value: BigDecimal('1.234567'), currency: 'EUR' } }] }

      expect { ct_xml(SEPA::Profiles::ISO::SCT_09, regulatory_reportings: [reporting]) }.to raise_error(SEPA::SchemaValidationError)
    end
  end

  describe 'fields a schema does not know' do
    it 'rejects a debtor agent instruction code next to its text in a text-only schema' do
      attributes = { instruction_for_debtor_agent: 'Text', instruction_for_debtor_agent_code: 'ABCD' }

      expect(children(ct_xml(SEPA::Profiles::ISO::SCT_13, attributes), '//CdtTrfTxInf/InstrForDbtrAgt')).to eq %w[Cd InstrInf]
      expect { ct_xml(SEPA::Profiles::ISO::SCT_09, attributes) }.to raise_error(SEPA::SchemaValidationError)
    end

    it 'rejects a proprietary reporting type before v10' do
      attributes = { regulatory_reportings: [{ indicator: 'CRED', details: [{ type_proprietary: 'CUSTOM' }] }] }

      expect(ct_xml(SEPA::Profiles::ISO::SCT_13, attributes)).to have_xml('//RgltryRptg/Dtls/Tp/Prtry', 'CUSTOM')
      expect { ct_xml(SEPA::Profiles::ISO::SCT_09, attributes) }.to raise_error(SEPA::SchemaValidationError)
    end

    it 'rejects an initiation source in a direct debit' do
      sdd = build_dd(SEPA::Profiles::ISO::SDD_12) { |message| message.add_transaction(direct_debit_transaction) }
      sdd.initiation_source_name = 'Software'

      expect { sdd.to_xml }.to raise_error(SEPA::SchemaValidationError)
    end

    it 'writes or rejects the address and contact of the original creditor' do
      original = SEPA::CreditorAccount.new(name: 'Former', address: SEPA::CreditorAddress.new(country_code: 'DE', town_name: 'Berlin'),
                                           creditor_identifier: SEPA::TestData::CREDITOR_IDENTIFIER,
                                           contact_details: SEPA::ContactDetails.new(name: 'Contact'))

      expect(children(dd_xml(SEPA::Profiles::ISO::SDD_08, original_creditor_account: original), '//OrgnlCdtrSchmeId')).to eq %w[Nm PstlAdr Id CtctDtls]
      expect { dd_xml(SEPA::Profiles::ISO::SDD_EPC_003_02, original_creditor_account: original) }.to raise_error(SEPA::SchemaValidationError)
    end
  end

  it 'writes every contact detail in schema order' do
    contact = SEPA::ContactDetails.new(name: 'Contact', email_address: 'a@example.com', preferred_method: 'MAIL',
                                       other_contacts: [{ channel_type: 'CHAT', id: 'handle' }])

    expect(children(ct_xml(SEPA::Profiles::ISO::SCT_13, {}, contact_details: contact), '//Dbtr/CtctDtls')).to eq %w[Nm EmailAdr Othr PrefrdMtd]
  end
end
