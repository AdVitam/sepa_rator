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
    it 'defaults to SLEV in a SEPA payment only' do
      expect(ct_xml(SEPA::Profiles::ISO::SCT_09)).to have_xml('//PmtInf/ChrgBr', 'SLEV')
      [nil, 'URGP'].each do |service_level|
        expect(ct_xml(SEPA::Profiles::ISO::SCT_09, service_level: service_level)).not_to have_xml('//ChrgBr')
      end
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

    it 'writes NOTPROVIDED next to the LEI of a bank without BIC, as the EPC requires' do
      lei = { bic: nil, agent_lei: SEPA::TestData::LEI }

      expect(children(ct_xml(SEPA::Profiles::EPC::SCT_09, {}, lei), '//DbtrAgt/FinInstnId')).to eq %w[LEI Othr]
      expect(children(dd_xml(SEPA::Profiles::EPC::SDD_08, {}, lei), '//CdtrAgt/FinInstnId')).to eq %w[LEI Othr]
      expect(children(dd_xml(SEPA::Profiles::EPC::SDD_08, lei), '//DbtrAgt/FinInstnId')).to eq %w[LEI Othr]
    end

    it 'does not write it for the bank of the beneficiary, which is optional' do
      expect(children(ct_xml(SEPA::Profiles::ISO::SCT_09, bic: nil, agent_lei: SEPA::TestData::LEI), '//CdtrAgt/FinInstnId')).to eq %w[LEI]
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

    it 'writes the former creditor identifier given without a name' do
      original = SEPA::CreditorAccount.new(creditor_identifier: 'NL53ZZZ091734220000')
      xml = dd_xml(SEPA::Profiles::EPC::SDD_08, original_creditor_account: original)

      expect(children(xml, '//OrgnlCdtrSchmeId')).to eq %w[Id]
      expect(xml).to have_xml('//OrgnlCdtrSchmeId/Id/PrvtId/Othr/Id', 'NL53ZZZ091734220000')
    end

    it 'writes or rejects the address and contact of the original creditor' do
      original = SEPA::CreditorAccount.new(name: 'Former', address: SEPA::Address.new(country_code: 'DE', town_name: 'Berlin'),
                                           creditor_identifier: SEPA::TestData::CREDITOR_IDENTIFIER,
                                           contact_details: SEPA::ContactDetails.new(name: 'Contact'))

      expect(children(dd_xml(SEPA::Profiles::ISO::SDD_08, original_creditor_account: original), '//OrgnlCdtrSchmeId')).to eq %w[Nm PstlAdr Id CtctDtls]
      expect { dd_xml(SEPA::Profiles::ISO::SDD_EPC_003_02, original_creditor_account: original) }.to raise_error(SEPA::SchemaValidationError)
    end
  end

  describe 'creditor identifier in InitgPty' do
    let(:lei) { { initiating_party_lei: SEPA::TestData::LEI } }
    let(:bic) { { initiating_party_bic: SEPA::TestData::DEBTOR_BIC } }

    it 'gives way to the identifiers of the sender, a single one being allowed' do
      [SEPA::Profiles::EPC::SDD_08, SEPA::Profiles::ISO::SDD_08].each do |profile|
        expect(dd_xml(profile)).to have_xml('//InitgPty/Id/OrgId/Othr/Id', SEPA::TestData::CREDITOR_IDENTIFIER)
        expect(children(dd_xml(profile, {}, lei), '//InitgPty/Id/OrgId')).to eq %w[LEI]
        expect(children(dd_xml(profile, {}, bic), '//InitgPty/Id/OrgId')).to eq %w[AnyBIC]
      end
    end

    it 'is left out by the CFONB profiles' do
      [SEPA::Profiles::CFONB::SDD_02, SEPA::Profiles::CFONB::SDD_08, SEPA::Profiles::CFONB::SDD_12].each do |profile|
        xml = dd_xml(profile)

        expect(children(xml, '//InitgPty')).to eq %w[Nm]
        expect(xml).to have_xml('//CdtrSchmeId/Id/PrvtId/Othr/Id', SEPA::TestData::CREDITOR_IDENTIFIER)
      end
      expect(children(dd_xml(SEPA::Profiles::CFONB::SDD_08, {}, lei), '//InitgPty/Id/OrgId')).to eq %w[LEI]
    end
  end

  describe 'organisation identification' do
    def identification_xml(identifier_field, scheme_field, scheme)
      ct_xml(SEPA::Profiles::ISO::SCT_09, {}, identifier_field => 'ID123', scheme_field => scheme)
    end

    [[:initiating_party_identifier, :initiating_party_scheme, '//InitgPty/Id/OrgId/Othr'],
     [:debtor_identifier, :debtor_identifier_scheme, '//Dbtr/Id/OrgId/Othr']].each do |identifier, field, path|
      it "writes an ISO code of #{field} in Cd" do
        xml = identification_xml(identifier, field, 'BANK')

        expect(xml).to have_xml("#{path}/Id", 'ID123')
        expect(xml).to have_xml("#{path}/SchmeNm/Cd", 'BANK')
      end

      it "writes any other #{field} in Prtry" do
        expect(identification_xml(identifier, field, 'SIREN')).to have_xml("#{path}/SchmeNm/Prtry", 'SIREN')
      end

      it "writes the identifier without #{field}" do
        expect(children(identification_xml(identifier, field, nil), path)).to eq %w[Id]
      end
    end

    it 'never writes the identifier of one party in the other' do
      initiator = { initiating_party_identifier: 'INITIATOR', initiating_party_scheme: 'CUST' }
      debtor = { debtor_identifier: 'DEBTOR' }
      identifiers = lambda do |account|
        doc = Nokogiri::XML(ct_xml(SEPA::Profiles::ISO::SCT_09, {}, account)).remove_namespaces!
        [doc.xpath('//InitgPty/Id//Othr//text()[normalize-space()]').map(&:text),
         doc.xpath('//Dbtr/Id//Othr//text()[normalize-space()]').map(&:text)]
      end

      expect(identifiers.call(initiator)).to eq([%w[INITIATOR CUST], []])
      expect(identifiers.call(debtor)).to eq([[], %w[DEBTOR]])
      expect(identifiers.call({ **initiator, **debtor })).to eq([%w[INITIATOR CUST], %w[DEBTOR]])
      expect(identifiers.call({ initiating_party_identifier: 'INITIATOR', **debtor, debtor_identifier_scheme: 'BANK' }))
        .to eq([%w[INITIATOR], %w[DEBTOR BANK]])
    end

    it 'writes the debtor identifier between the address and the contact details' do
      account = { debtor_identifier: 'ID123', debtor_identifier_scheme: 'BANK',
                  address: SEPA::Address.new(country_code: 'FI', town_name: 'Helsinki'), contact_details: SEPA::ContactDetails.new(name: 'Contact') }

      [SEPA::Profiles::EPC::SCT_09, SEPA::Profiles::EPC::SCT_13].each do |profile|
        expect(children(ct_xml(profile, {}, account), '//Dbtr')).to eq %w[Nm PstlAdr Id CtctDtls]
      end
    end

    it 'keeps the BIC and LEI of the sender out of the debtor' do
      sender = { initiating_party_bic: 'DEUTDEFFXXX', initiating_party_lei: '529900T8BM49AURSDO55' }

      expect(children(ct_xml(SEPA::Profiles::ISO::SCT_09, {}, sender), '//Dbtr')).to eq %w[Nm]
      expect(children(ct_xml(SEPA::Profiles::ISO::SCT_09, {}, { **sender, debtor_identifier: 'ID123' }), '//Dbtr/Id/OrgId')).to eq %w[Othr]
    end

    it 'refuses misplaced slashes in the debtor identifier under the EPC rules' do
      expect { ct_xml(SEPA::Profiles::EPC::SCT_09, {}, debtor_identifier: 'A//B') }
        .to raise_error(SEPA::ValidationError, /account\.debtor_identifier must not/)
    end

    it 'rejects a debtor identifier the schema has no room for' do
      attributes = { debtor_identifier: 'X' * 36 }

      expect(ct_xml(SEPA::Profiles::ISO::SCT_13, {}, attributes)).to have_xml('//Dbtr/Id/OrgId/Othr/Id', 'X' * 36)
      expect { ct_xml(SEPA::Profiles::ISO::SCT_09, {}, attributes) }.to raise_error(SEPA::SchemaValidationError)
    end
  end

  # The tags are spelled out: reading them from XmlBuilder would hide two swapped ones.
  describe 'tags' do
    def tags(xml, xpath) = Nokogiri::XML(xml).remove_namespaces!.at_xpath(xpath).element_children.map { |node| [node.name, node.text.gsub(/\s+/, ' ').strip] }

    it 'writes every address field under its own tag' do
      address = SEPA::Address.new(
        care_of: 'Care', department: 'Department', sub_department: 'Sub', street_name: 'Street', building_number: '1', building_name: 'Building',
        floor: '2', unit_number: '3', post_box: '4', room: '5', post_code: '6', town_name: 'Town', town_location_name: 'Location',
        district_name: 'District', country_sub_division: 'Division', country_code: 'DE', address_line1: 'Line 1', address_line2: 'Line 2'
      )

      expect(tags(ct_xml(SEPA::Profiles::ISO::SCT_13, {}, address: address), '//Dbtr/PstlAdr')).to eq(
        [%w[CareOf Care], %w[Dept Department], %w[SubDept Sub], %w[StrtNm Street], %w[BldgNb 1], %w[BldgNm Building], %w[Flr 2], %w[UnitNb 3],
         %w[PstBx 4], %w[Room 5], %w[PstCd 6], %w[TwnNm Town], %w[TwnLctnNm Location], %w[DstrctNm District], %w[CtrySubDvsn Division],
         %w[Ctry DE], ['AdrLine', 'Line 1'], ['AdrLine', 'Line 2']]
      )
    end

    it 'writes every contact detail under its own tag' do
      contact = SEPA::ContactDetails.new(
        name_prefix: 'DOCT', name: 'Contact', phone_number: '+49-1', mobile_number: '+49-2', fax_number: '+49-3', url_address: 'https://example.com',
        email_address: 'a@example.com', email_purpose: 'Purpose', job_title: 'Job', responsibility: 'Responsibility', department: 'Department',
        other_contacts: [{ channel_type: 'CHAT', id: 'handle' }], preferred_method: 'MAIL'
      )

      expect(tags(ct_xml(SEPA::Profiles::ISO::SCT_13, {}, contact_details: contact), '//Dbtr/CtctDtls')).to eq(
        [%w[NmPrfx DOCT], %w[Nm Contact], %w[PhneNb +49-1], %w[MobNb +49-2], %w[FaxNb +49-3], %w[URLAdr https://example.com],
         %w[EmailAdr a@example.com], %w[EmailPurp Purpose], %w[JobTitl Job], %w[Rspnsblty Responsibility], %w[Dept Department],
         ['Othr', 'CHAT handle'], %w[PrefrdMtd MAIL]]
      )
    end
  end
end
